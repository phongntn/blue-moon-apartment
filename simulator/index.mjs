import { createHash, randomInt } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

const stop = new AbortController();
for (const event of ['SIGINT', 'SIGTERM']) {
  process.once(event, () => stop.abort());
}

const baseUrl = (process.env.SIM_API_URL || 'http://127.0.0.1:3000/api/v1').replace(/\/+$/, '');
const username = process.env.SIM_USERNAME || 'admin';
const password = process.env.SIM_PASSWORD || 'BlueMoonLocal!2026';
const apartmentCodes = [...new Set((process.env.SIM_APARTMENTS || 'A0601,A0602').split(',').map((code) => code.trim()).filter(Boolean))];
const plates = Array.from({ length: 160 }, (_, index) => `30A${20001 + index}`);
// Common brands get more slots in the sample pool; the mix is illustrative.
const brands = [
  'VinFast', 'VinFast', 'VinFast', 'VinFast', 'Toyota', 'Toyota', 'Toyota',
  'Hyundai', 'Hyundai', 'Mitsubishi', 'Mitsubishi', 'Ford', 'Ford',
  'Kia', 'Mazda', 'Honda', 'Suzuki', 'Nissan',
];
const colors = ['Trắng', 'Trắng', 'Đen', 'Đen', 'Bạc', 'Xám', 'Đỏ', 'Xanh dương', 'Xanh rêu', 'Nâu', 'Vàng cát'];
const vehicleProfiles = new Map();
const monthCount = integerOption('SIM_MONTHS', 3, 1, 12);
const monthSeconds = integerOption('SIM_MONTH_SECONDS', 30, 1, 3600);
const parkingCycles = integerOption('SIM_PARKING_CYCLES', 0, 0, 10000);
const initialParked = integerOption('SIM_INITIAL_PARKED', 5, 0, plates.length);
const skipLastWater = (process.env.SIM_SKIP_LAST_WATER_FOR || '').trim();
const monthlyParkingRate = integerOption('SIM_MONTHLY_PARKING_RATE', 1200000, 0, 99_999_999_999_999);
const note = '[MÔ PHỎNG] Công tơ Blue Moon Simulator';

function integerOption(name, fallback, minimum, maximum) {
  const value = Number(process.env[name] || fallback);
  if (!Number.isInteger(value) || value < minimum || value > maximum) {
    throw new Error(`${name} phải là số nguyên từ ${minimum} đến ${maximum}.`);
  }
  return value;
}

function log(group, message) {
  console.log(`${new Date().toISOString()} [${group}] ${message}`);
}

function vietnamPeriod() {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh', year: 'numeric', month: '2-digit',
  }).formatToParts(new Date());
  return `${parts.find((part) => part.type === 'year').value}-${parts.find((part) => part.type === 'month').value}`;
}

function shiftMonth(period, offset) {
  const [year, month] = period.split('-').map(Number);
  return new Date(Date.UTC(year, month - 1 + offset, 1)).toISOString().slice(0, 7);
}

class ApiError extends Error {
  constructor(status, payload) {
    const error = payload?.error;
    const fields = error?.fields?.map(({ field, reason }) => `${field}: ${reason}`).join(', ');
    super(`${error?.code || status}: ${error?.message || 'API request failed'}${fields ? ` (${fields})` : ''}`);
    this.status = status;
    this.code = error?.code;
  }
}

class ApiClient {
  session = null;
  expiresAt = 0;
  authentication = null;

  async request(path, body, token) {
    const headers = { Accept: 'application/json' };
    if (token) headers.Authorization = `Bearer ${token}`;
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    const response = await fetch(`${baseUrl}${path}`, {
      method: body === undefined ? 'GET' : 'POST',
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.any([stop.signal, AbortSignal.timeout(15000)]),
    });
    const payload = await response.json();
    if (!response.ok) throw new ApiError(response.status, payload);
    return payload.data;
  }

  async authenticate() {
    if (this.session?.refreshToken) {
      try {
        return await this.request('/auth/refresh', { refreshToken: this.session.refreshToken });
      } catch (error) {
        if (!(error instanceof ApiError) || error.status !== 401) throw error;
      }
    }
    return this.request('/auth/login', { username, password });
  }

  async token() {
    if (this.session && Date.now() < this.expiresAt) return this.session.accessToken;
    this.authentication ??= this.authenticate().then((session) => {
      if (session.user.role !== 'ADMIN') throw new Error('Simulator cần tài khoản ADMIN để ghi chỉ số.');
      this.session = session;
      this.expiresAt = Date.now() + (session.expiresIn - 30) * 1000;
      return session.accessToken;
    }).finally(() => { this.authentication = null; });
    return this.authentication;
  }

  async send(path, body) {
    const token = await this.token();
    try {
      return await this.request(path, body, token);
    } catch (error) {
      // Authentication is checked before business logic, so a 401 is safe to retry.
      if (!(error instanceof ApiError) || error.status !== 401) throw error;
      if (this.session?.accessToken === token) this.expiresAt = 0;
      return this.request(path, body, await this.token());
    }
  }
}

function randomItem(items) {
  return items[randomInt(items.length)];
}

function displayPlate(plate) {
  return plate.replace(/^(\d{2}[A-Z])(\d{3})(\d{2})$/, '$1-$2.$3');
}

async function prepareVehicleProfiles(api) {
  for (const plate of plates) {
    const hash = createHash('sha256').update(plate).digest();
    const profile = await api.send('/parking-vehicles', {
      licensePlate: plate,
      brand: brands[hash[0] % brands.length],
      color: colors[hash[1] % colors.length],
    });
    vehicleProfiles.set(plate, profile);
  }
  log('HỒ SƠ XE', `Đã ghi nhận hãng và màu cho ${vehicleProfiles.size} xe giả lập.`);
}

async function prepareMonthlyParkingRate(api, period) {
  const fee = (await api.send('/fee-types')).find((item) => item.code === 'PARKING_MONTHLY');
  if (!fee) throw new Error('Chưa có loại phí PARKING_MONTHLY.');
  if (fee.status !== 'ACTIVE') {
    log('VÉ THÁNG', 'Loại phí vé tháng đang ngừng áp dụng.');
    return;
  }
  if (fee.rates.length > 0) {
    const rate = fee.currentRate;
    log('VÉ THÁNG', rate
      ? `Đã có đơn giá ${rate.unitPrice} đ/${rate.unit}.`
      : 'Đã có biểu phí, nhưng chưa có mức giá áp dụng cho kỳ hiện tại.');
    return;
  }
  try {
    const rate = await api.send(`/fee-types/${fee.id}/rates`, {
      unitPrice: String(monthlyParkingRate),
      unit: 'vé/tháng',
      effectiveFrom: `${period}-01`,
      initialOnly: true,
    });
    log('VÉ THÁNG', `Đã tạo đơn giá mẫu ${rate.unitPrice} đ/${rate.unit} từ ${rate.effectiveFrom}.`);
  } catch (error) {
    if (!(error instanceof ApiError) || error.code !== 'RATE_ALREADY_CONFIGURED') throw error;
    log('VÉ THÁNG', 'Đã có đơn giá được cấu hình trong lúc khởi tạo.');
  }
}

async function findFreeSpace(api) {
  const areas = (await api.send('/parking-areas')).filter((area) =>
    area.status === 'ACTIVE' && area.vehicleType === 'CAR' && area.available > 0,
  );
  while (areas.length) {
    const [area] = areas.splice(randomInt(areas.length), 1);
    const spaces = (await api.send(`/parking-areas/${area.id}/spaces`)).filter((space) =>
      space.vehicleType === 'CAR' && space.operationalStatus === 'AVAILABLE' && space.occupancyStatus !== 'OCCUPIED',
    );
    if (spaces.length) return { area, space: randomItem(spaces) };
  }
  return null;
}

async function openSimulatedSessions(api) {
  return (await api.send('/parking-sessions?open=true')).filter((session) => plates.includes(session.licensePlate));
}

async function enterCar(api, inside, lastPlate, group = 'XE VÀO') {
  const occupiedPlates = new Set(inside.map((session) => session.licensePlate));
  const outside = plates.filter((plate) => !occupiedPlates.has(plate));
  if (!outside.length) {
    log(`${group}/CHỜ`, 'Tất cả xe giả lập đang nằm trong bãi.');
    return null;
  }
  const spot = await findFreeSpace(api);
  if (!spot) {
    log(`${group}/CHỜ`, 'Chưa có ô đỗ ô tô trống.');
    return null;
  }
  const different = outside.filter((plate) => plate !== lastPlate);
  const plate = randomItem(different.length ? different : outside);
  const result = await api.send('/parking-sessions/check-in', {
    licensePlate: plate,
    vehicleType: 'CAR',
    areaId: spot.area.id,
    spaceCode: spot.space.code,
  });
  const profile = vehicleProfiles.get(plate);
  log(group, `${displayPlate(result.licensePlate)} | ${profile.brand} ${profile.color} | hầm ${result.areaCode} | ô ${result.spaceCode} | session ${result.id}`);
  return result;
}

async function parkingStream(group, signal, tick) {
  // Each stream draws its own interval, including when an event cannot be sent.
  while (!signal.aborted) {
    try {
      await delay(randomInt(5000, 10001), undefined, { signal });
      await tick();
    } catch (error) {
      if (signal.aborted) return;
      log(`${group}/LỖI`, `${error.message}. Chu kỳ tiếp theo sẽ đối chiếu các lượt đang mở.`);
    }
  }
}

async function simulateParking(api) {
  const finished = new AbortController();
  const signal = AbortSignal.any([stop.signal, finished.signal]);
  let completed = 0;
  let lastPlate;
  let exitingSessionId;

  // Provide an initial population so the exit stream can operate from its first tick.
  try {
    const inside = await openSimulatedSessions(api);
    const target = parkingCycles ? Math.min(initialParked, parkingCycles) : initialParked;
    while (inside.length < target && !signal.aborted) {
      const result = await enterCar(api, inside, lastPlate, 'XE BAN ĐẦU');
      if (!result) break;
      inside.push(result);
      lastPlate = result.licensePlate;
    }
    log('BÃI XE', `${inside.length} xe giả lập đang đỗ khi bắt đầu bộ hẹn giờ.`);
  } catch (error) {
    if (signal.aborted) return;
    log('BÃI XE/LỖI', `Không thể khởi tạo đủ xe ban đầu: ${error.message}`);
  }

  const entries = parkingStream('XE VÀO', signal, async () => {
    const inside = await openSimulatedSessions(api);
    if (parkingCycles) {
      // A checkout may have committed while its response is still in flight.
      const uncountedExit = exitingSessionId && !inside.some((car) => car.id === exitingSessionId) ? 1 : 0;
      if (completed + inside.length + uncountedExit >= parkingCycles) return;
    }
    if (signal.aborted) return;
    const result = await enterCar(api, inside, lastPlate);
    if (result) lastPlate = result.licensePlate;
  });

  const exits = parkingStream('XE RA', signal, async () => {
    const inside = await openSimulatedSessions(api);
    if (!inside.length) {
      log('XE RA/CHỜ', 'Không có xe giả lập đang đỗ.');
      return;
    }
    const car = randomItem(inside);
    exitingSessionId = car.id;
    try {
      const result = await api.send(`/parking-sessions/${car.id}/check-out`, {});
      completed++;
      const profile = vehicleProfiles.get(result.licensePlate);
      log('XE RA', `${displayPlate(result.licensePlate)} | ${profile.brand} ${profile.color} | hầm ${result.areaCode} | ô ${result.spaceCode || '—'} | phí ${result.fee} đ | session ${result.id}`);
      if (parkingCycles && completed >= parkingCycles) finished.abort();
    } finally {
      exitingSessionId = undefined;
    }
  });

  await Promise.all([entries, exits]);
}

function addConsumption(reading, consumption) {
  const [whole, fraction = ''] = reading.split('.');
  const scaled = BigInt(whole) * 1000n + BigInt(fraction.padEnd(3, '0')) + BigInt(consumption) * 1000n;
  return `${scaled / 1000n}.${String(scaled % 1000n).padStart(3, '0')}`;
}

const utilities = [
  { type: 'ELECTRICITY', label: 'ĐIỆN', initial: 1000, difference: 150, variation: 12 },
  { type: 'WATER', label: 'NƯỚC', initial: 50, difference: 12, variation: 2 },
];

async function sendReading(api, apartment, utility, period, apartmentIndex) {
  const path = `/apartments/${apartment.id}/utility-readings`;
  const readings = await api.send(`${path}?utilityType=${utility.type}`);
  const existing = readings.find((reading) => reading.period === period);
  if (existing) {
    log(utility.label, `${apartment.apartmentNumber} | ${period} | đã chốt ${existing.currentReading} ${existing.unit}`);
    return;
  }
  if (readings.some((reading) => reading.period > period)) {
    log(`${utility.label}/BỎ QUA`, `${apartment.apartmentNumber} | ${period} | đã có chỉ số của kỳ sau.`);
    return;
  }
  const previous = readings.filter((reading) => reading.period < period)
    .sort((a, b) => b.period.localeCompare(a.period))[0];
  const before = previous?.currentReading ?? String(utility.initial * (apartmentIndex + 1));
  const month = Number(period.slice(-2));
  const consumption = utility.difference + ((month + apartmentIndex) % 4) * utility.variation;
  const reading = await api.send(path, {
    utilityType: utility.type,
    period,
    currentReading: addConsumption(before, consumption),
    ...(previous ? {} : { previousReading: before }),
    note,
  });
  log(utility.label, `${apartment.apartmentNumber} | ${period} | ${reading.previousReading} → ${reading.currentReading} ${reading.unit} | tiêu thụ ${reading.consumption} | ${reading.charge?.amount ?? 'chưa có đơn giá'} đ`);
}

async function simulateUtilities(api, periods, apartments) {
  const startedAt = Date.now();
  for (const [periodIndex, period] of periods.entries()) {
    const target = startedAt + (periodIndex + 1) * monthSeconds * 1000;
    await delay(Math.max(0, target - Date.now()), undefined, { signal: stop.signal });
    log('KỲ', `Chốt điện nước tháng ${period} (${periodIndex + 1}/${periods.length}).`);

    for (const [apartmentIndex, apartment] of apartments.entries()) {
      try {
        for (const utility of utilities) {
          const omit = periodIndex === periods.length - 1 && utility.type === 'WATER' && apartment.apartmentNumber === skipLastWater;
          if (omit) log('NƯỚC/MÔ PHỎNG LỖI', `${apartment.apartmentNumber} | ${period} | chưa gửi chỉ số nước.`);
          else await sendReading(api, apartment, utility, period, apartmentIndex);
        }
        const preview = await api.send(`/apartments/${apartment.id}/invoice-preview?period=${period}`);
        const detail = preview.missing.map(({ feeCode, reason }) => `${feeCode}: ${reason}`).join(', ');
        const status = preview.issuedInvoiceId ? 'đã phát hành' : preview.issuable ? 'sẵn sàng phát hành' : `thiếu dữ liệu (${detail})`;
        log('HÓA ĐƠN XEM TRƯỚC', `${preview.invoiceNumber} | ${preview.totalAmount} đ | ${status}`);
      } catch (error) {
        if (stop.signal.aborted) throw error;
        log('ĐIỆN NƯỚC/LỖI', `${apartment.apartmentNumber} | ${period} | ${error.message}`);
        // Stop the billing stream on a failed request so the next period cannot
        // incorporate a missing closing reading. Parking can keep running.
        log('ĐIỆN NƯỚC', 'Đã dừng chốt kỳ. Khởi động lại simulator để tiếp tục từ dữ liệu đã lưu.');
        return;
      }
    }
  }
  log('ĐIỆN NƯỚC', `Đã hoàn thành ${periods.length} kỳ. Admin có thể xem trước và phát hành hóa đơn.`);
}

async function main() {
  const current = vietnamPeriod();
  const first = process.env.SIM_START_PERIOD || shiftMonth(current, -monthCount);
  if (!/^\d{4}-(?:0[1-9]|1[0-2])$/.test(first) || shiftMonth(first, monthCount - 1) >= current) {
    throw new Error('Các kỳ giả lập phải là các tháng đã kết thúc. Kiểm tra SIM_START_PERIOD và SIM_MONTHS.');
  }
  const periods = Array.from({ length: monthCount }, (_, index) => shiftMonth(first, index));
  const api = new ApiClient();
  await api.token();
  const allApartments = await api.send('/apartments');
  const apartments = apartmentCodes.map((code) => {
    const apartment = allApartments.find((item) => item.apartmentNumber === code);
    if (!apartment) throw new Error(`Không tìm thấy căn hộ ${code}.`);
    return apartment;
  });
  if (!apartments.length) throw new Error('Cần ít nhất một căn hộ trong SIM_APARTMENTS.');
  await prepareMonthlyParkingRate(api, current);
  await prepareVehicleProfiles(api);
  log('SIMULATOR', `API ${baseUrl} | Hai luồng xe vào và xe ra độc lập 5–10 giây | ${apartments.map((apartment) => apartment.apartmentNumber).join(', ')} | ${periods.join(', ')} | ${monthSeconds} giây/kỳ`);
  await Promise.all([simulateParking(api), simulateUtilities(api, periods, apartments)]);
}

try {
  await main();
} catch (error) {
  if (!stop.signal.aborted) {
    log('SIMULATOR/LỖI', error.message);
    process.exitCode = 1;
    stop.abort();
  }
}
log('SIMULATOR', 'Đã dừng.');
