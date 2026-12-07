import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

const historySelect = {
    history_id: true,
    previous_status: true,
    new_status: true,
    changed_at: true,
    note: true,
    user_account: { select: { account_id: true, display_name: true, role: { select: { role_code: true } } } },
} as const;

function facilitySelect(fullHistory: boolean) {
    return {
        facility_id: true,
        facility_code: true,
        facility_name: true,
        facility_type: true,
        location_description: true,
        current_status: true,
        installed_on: true,
        facility_status_history: {
            select: historySelect,
            orderBy: { history_id: "desc" },
            ...(fullHistory ? {} : { take: 1 }),
        },
    } as const satisfies Prisma.facilitySelect;
}

export type FacilityRow = Prisma.facilityGetPayload<{ select: ReturnType<typeof facilitySelect> }>;

export function listFacilities(filters: { status: string | null; type: string | null }) {
    return prisma.facility.findMany({
        where: {
            ...(filters.status ? { current_status: filters.status } : {}),
            ...(filters.type ? { facility_type: filters.type } : {}),
        },
        orderBy: { facility_code: "asc" },
        select: facilitySelect(false),
    });
}

export function findFacility(id: bigint) {
    return prisma.facility.findUnique({ where: { facility_id: id }, select: facilitySelect(true) });
}

type CreateInput = {
    code: string;
    name: string;
    type: string;
    location: string;
    installedOn: Date | null;
    status: string;
    note: string | null;
    actor: bigint;
};

export async function createFacility(input: CreateInput) {
    try {
        return await prisma.$transaction(async (tx) => {
            const created = await tx.facility.create({
                data: {
                    facility_code: input.code,
                    facility_name: input.name,
                    facility_type: input.type,
                    location_description: input.location,
                    installed_on: input.installedOn,
                    current_status: input.status,
                },
                select: { facility_id: true },
            });
            // The first history row records who added the facility and its starting status.
            await tx.facility_status_history.create({
                data: {
                    facility_id: created.facility_id,
                    recorded_by_account_id: input.actor,
                    previous_status: null,
                    new_status: input.status,
                    note: input.note ?? "Thêm vào danh mục",
                },
            });
            const facility = await tx.facility.findUniqueOrThrow({ where: { facility_id: created.facility_id }, select: facilitySelect(true) });
            return { kind: "created", facility } as const;
        });
    } catch (error) {
        if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") return { kind: "code-used" } as const;
        throw error;
    }
}

type StatusInput = {
    facilityId: bigint;
    status: string;
    /** The status the technician saw before making the change. */
    expectedStatus: string;
    note: string | null;
    actor: bigint;
};

export function changeFacilityStatus(input: StatusInput) {
    return prisma.$transaction(async (tx) => {
        const rows = await tx.$queryRaw<{ current_status: string }[]>`
            SELECT current_status FROM blue_moon.facility WHERE facility_id = ${input.facilityId} FOR UPDATE
        `;
        if (rows.length === 0) return { kind: "facility-not-found" } as const;
        const current = rows[0].current_status;

        if (current !== input.expectedStatus) {
            // The same update sent again after a timeout is already recorded.
            const last = await tx.facility_status_history.findFirst({
                where: { facility_id: input.facilityId },
                orderBy: { history_id: "desc" },
                select: { previous_status: true, new_status: true, recorded_by_account_id: true },
            });
            const isRetry = last?.previous_status === input.expectedStatus && last.new_status === input.status &&
                last.recorded_by_account_id === input.actor && current === input.status;
            if (!isRetry) return { kind: "status-changed", current } as const;
        } else if (current === input.status) {
            return { kind: "same-status" } as const;
        } else {
            // A database trigger moves facility.current_status with this row.
            await tx.facility_status_history.create({
                data: {
                    facility_id: input.facilityId,
                    recorded_by_account_id: input.actor,
                    previous_status: current,
                    new_status: input.status,
                    note: input.note,
                },
            });
        }
        const facility = await tx.facility.findUniqueOrThrow({ where: { facility_id: input.facilityId }, select: facilitySelect(true) });
        return { kind: "ok", facility } as const;
    });
}
