param(
    [ValidateRange(1, 60)] [int] $IntervalSeconds = 1,
    [ValidateRange(1024, 65535)] [int] $Port = 55432,
    [switch] $Once,
    [string[]] $Table = @(),
    [ValidatePattern('^[a-z0-9][a-z0-9_-]*$')] [string] $ComposeProject,
    [switch] $Summary,
    [switch] $Billing,
    [ValidateNotNullOrEmpty()] [string] $Apartment = 'A0601',
    [ValidatePattern('^\d{4}-(0[1-9]|1[0-2])$')] [string] $Period
)

$ErrorActionPreference = 'Stop'
if ($Billing -and ($Summary -or $Table.Count -gt 0)) {
    throw 'Use -Billing separately from -Table and -Summary.'
}
if (-not $Billing -and ($PSBoundParameters.ContainsKey('Apartment') -or $PSBoundParameters.ContainsKey('Period'))) {
    throw 'Use -Billing with -Apartment or -Period.'
}
$defaultProject = 'blue-moon-data-sim'
if (-not $ComposeProject -and -not $PSBoundParameters.ContainsKey('Port')) {
    $ComposeProject = $defaultProject
}
if (-not $ComposeProject) {
    $databaseNames = @(docker ps -a --filter 'label=com.docker.compose.service=db' --format '{{.Names}}')
    if ($LASTEXITCODE -ne 0) { throw 'Could not identify Blue Moon databases.' }
    $portProjects = @()
    if ($databaseNames.Count -gt 0) {
        # HostConfig retains the published port even when a Compose container is stopped.
        $databaseInfo = @(docker inspect --format '{{.State.Running}}|{{json .HostConfig.PortBindings}}|{{json .Config.Labels}}' $databaseNames)
        if ($LASTEXITCODE -ne 0) { throw 'Could not inspect Blue Moon database port bindings.' }
        $portProjects = @($databaseInfo | ForEach-Object {
            $runningState, $bindingsJson, $labelsJson = $_ -split '\|', 3
            $project = (ConvertFrom-Json -InputObject $labelsJson).'com.docker.compose.project'
            $bindings = (ConvertFrom-Json -InputObject $bindingsJson).'5432/tcp'
            if ($project -match '^blue-moon-[a-z0-9_-]+$' -and @($bindings | Where-Object { $_.HostPort -eq [string]$Port }).Count -gt 0) {
                [pscustomobject]@{ Project = $project; Running = ($runningState -eq 'true') }
            }
        })
    }
    $runningProjects = @($portProjects | Where-Object Running | Select-Object -ExpandProperty Project -Unique)
    $candidateProjects = if ($runningProjects.Count -gt 0) { $runningProjects } else { @($portProjects | Select-Object -ExpandProperty Project -Unique) }
    $candidateProjects = @($candidateProjects | Where-Object { $_ })
    if ($candidateProjects.Count -gt 1) { throw "Multiple Blue Moon databases are configured for port $Port. Use -ComposeProject." }
    if ($candidateProjects.Count -eq 1) { $ComposeProject = $candidateProjects[0] }
    else {
        throw "No Blue Moon database is configured for port $Port. Start the intended Compose project or use -ComposeProject."
    }
}
$volume = "${ComposeProject}_postgres_data"
docker volume inspect $volume --format '{{.Name}}' | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Could not find the existing Blue Moon database volume $volume." }
$backendImage = docker inspect "${ComposeProject}-backend-1" --format '{{.Image}}' 2>$null
if ($LASTEXITCODE -ne 0 -and $ComposeProject -ne $defaultProject) {
    $backendImage = docker inspect "${defaultProject}-backend-1" --format '{{.Image}}'
}
if ($LASTEXITCODE -ne 0) { throw 'Could not find a local Blue Moon backend image with Prisma.' }

$running = @(docker ps --filter "volume=$volume" --format '{{.Names}}')
if ($LASTEXITCODE -ne 0 -or $running.Count -gt 1) { throw 'Could not identify the active database for the Blue Moon volume.' }
$ownsDatabase = $running.Count -eq 0
$source = if ($ownsDatabase) { "${ComposeProject}-db-1" } else { $running[0] }
$container = $source
$client = "blue-moon-watch-prisma-$PID"
$sourceEnv = docker inspect $source --format '{{json .Config.Env}}'
if ($LASTEXITCODE -ne 0) { throw 'Could not read local PostgreSQL settings.' }
$settings = @{}
foreach ($entry in (ConvertFrom-Json -InputObject $sourceEnv)) {
    $key, $value = $entry -split '=', 2
    $settings[$key] = $value
}
if ($settings.POSTGRES_DB -ne 'blue_moon' -or $settings.POSTGRES_USER -ne 'blue_moon' -or -not $settings.POSTGRES_PASSWORD) {
    throw 'Expected a Blue Moon local PostgreSQL container with its original connection settings.'
}

$query = @'
import { emitKeypressEvents } from "node:readline";
import { setTimeout as delay } from "node:timers/promises";
import { prisma } from "file:///app/src/db.ts";

const serialize = (_key, value) => typeof value === "bigint" ? value.toString() : value;
const tableFilter = new Set(JSON.parse(process.env.BLUE_MOON_WATCH_TABLES ?? "[]"));
const once = process.env.BLUE_MOON_WATCH_ONCE === "1";
const summary = process.env.BLUE_MOON_WATCH_SUMMARY === "1";
const billing = JSON.parse(process.env.BLUE_MOON_WATCH_BILLING ?? "null");
const interactive = !once && process.stdin.isTTY && process.stdout.isTTY;
const columns = () => process.stdout.columns || 120;
const pageHeight = () => Math.max(1, (process.stdout.rows || 24) - 3);
const stop = new AbortController();
const databaseLabel = process.env.BLUE_MOON_WATCH_LABEL ?? "Blue Moon";

function cellText(column, value) {
  if (value === null) return "NULL";
  if (/password|token.*hash/i.test(column)) return "[hidden]";
  if (value instanceof Date) return value.toISOString();

  const serializable = typeof value?.toJSON === "function" ? value.toJSON() : value;
  const text = typeof serializable === "object" ? JSON.stringify(serializable, serialize) : String(serializable);
  return text.replace(/[\x00-\x1f\x7f-\x9f]/g, (character) =>
    `\\u${character.charCodeAt(0).toString(16).padStart(4, "0")}`);
}

function tableLines(rows, width, separateRows = true) {
  const lines = [];
  if (rows.length === 0) return lines;

  const columns = Object.keys(rows[0]);
  const headers = ["#", ...columns].map((header) => Array.from(header));
  const cells = rows.map((row, index) => [
    String(index + 1), ...columns.map((column) => cellText(column, row[column])),
  ].map((value) => Array.from(value)));
  const widths = headers.map((header, index) => Math.min(34, Math.max(1, width - 8), cells.reduce(
    (width, row) => Math.max(width, row[index].length), header.length,
  )));

  const groups = [[0]];
  let usedWidth = widths[0] + 4;
  for (let index = 1; index < widths.length; index++) {
    const columnWidth = widths[index] + 3;
    if (usedWidth + columnWidth > width && groups.at(-1).length > 1) {
      groups.push([0]);
      usedWidth = widths[0] + 4;
    }
    groups.at(-1).push(index);
    usedWidth += columnWidth;
  }

  for (const group of groups) {
    const divider = `+${group.map((index) => "-".repeat(widths[index] + 2)).join("+")}+`;
    const printRow = (row) => {
      const height = Math.max(1, ...group.map((index) => Math.ceil(row[index].length / widths[index])));
      for (let line = 0; line < height; line++) {
        const values = group.map((index) => {
          const width = widths[index];
          const fragment = row[index].slice(line * width, (line + 1) * width);
          return fragment.join("") + " ".repeat(width - fragment.length);
        });
        lines.push(`| ${values.join(" | ")} |`);
      }
    };

    lines.push(divider);
    printRow(headers);
    lines.push(divider);
    for (const row of cells) {
      printRow(row);
      if (separateRows) lines.push(divider);
    }
    if (!separateRows) lines.push(divider);
  }
  return lines;
}

async function readDatabase() {
  return prisma.$transaction(async (tx) => {
    await tx.$executeRaw`SET TRANSACTION READ ONLY`;
    const tables = await tx.$queryRaw`
      SELECT table_name, format('%I.%I', table_schema, table_name) AS sql_name
      FROM information_schema.tables
      WHERE table_schema = 'blue_moon' AND table_type = 'BASE TABLE'
      ORDER BY table_name
    `;
    if (tables.length === 0) throw new Error("Schema blue_moon has no visible tables");
    const shown = tableFilter.size > 0
      ? tables.filter(({ table_name }) => tableFilter.has(table_name))
      : tables;
    if (tableFilter.size > 0 && shown.length !== tableFilter.size) {
      const available = new Set(shown.map(({ table_name }) => table_name));
      const missing = [...tableFilter].filter((name) => !available.has(name));
      throw new Error(`Unknown tables: ${missing.join(", ")}`);
    }

    const data = [];
    for (const { table_name, sql_name } of shown) {
      if (summary) {
        const [{ record_count }] = await tx.$queryRawUnsafe(`SELECT count(*) AS record_count FROM ${sql_name}`);
        data.push({ table: table_name, count: record_count });
      } else {
        const rows = await tx.$queryRawUnsafe(`SELECT t.* FROM ${sql_name} AS t ORDER BY to_jsonb(t)::text`);
        data.push({ table: table_name, count: BigInt(rows.length), rows });
      }
    }
    return data;
  }, { isolationLevel: "RepeatableRead", timeout: 60_000 });
}

async function readBilling() {
  const { previewInvoice } = await import("file:///app/src/services/invoice.service.ts");
  const { currentPeriod, formatPeriod } = await import("file:///app/src/utils/inputs.ts");
  const period = billing.period || formatPeriod(currentPeriod());
  const apartment = await prisma.apartment.findUnique({
    where: { apartment_number: billing.apartment },
    select: { apartment_id: true },
  });
  if (!apartment) throw new Error(`Apartment ${billing.apartment} was not found`);

  const result = await previewInvoice({ role: "ADMIN" }, apartment.apartment_id.toString(), { period });
  if (result.kind !== "ok") {
    const detail = result.fields?.map(({ field, reason }) => `${field}: ${reason}`).join(", ");
    throw new Error(`Invoice preview failed: ${detail || result.kind}`);
  }

  const preview = result.data;
  const status = preview.issuedInvoiceId !== null ? "ALREADY_EXISTS"
    : preview.issuable ? "READY"
    : preview.missing.length > 0 ? "MISSING_INPUTS" : "NOTHING_TO_BILL";
  const invoice = [{
    apartment: preview.apartmentNumber,
    period: preview.period,
    invoice_number: preview.invoiceNumber,
    status,
    preview_total_vnd: preview.totalAmount,
    existing_invoice_id: preview.issuedInvoiceId,
  }];
  const charges = preview.lines.map(({ feeCode, quantity, unit, unitPrice, amount }) => ({
    fee_code: feeCode, quantity, unit, unit_price_vnd: unitPrice, amount_vnd: amount,
  }));
  const missing = preview.missing.map(({ feeCode, reason }) => ({ fee_code: feeCode, reason }));

  return [
    { table: "invoice_preview", rows: invoice, count: BigInt(invoice.length) },
    { table: "missing_inputs", rows: missing, count: BigInt(missing.length) },
    { table: "charges", rows: charges, count: BigInt(charges.length) },
  ];
}

let title = databaseLabel + " | Reading database...";
let data = [];
let lines = [];
let offset = 0;
let previousError;

function drawScreen() {
  const height = pageHeight();
  offset = Math.max(0, Math.min(offset, lines.length - height));
  const bottom = Math.min(lines.length, offset + height);
  const range = lines.length ? `${offset + 1}-${bottom}/${lines.length}` : "0/0";
  const footer = `Lines ${range} | Up/Down, PgUp/PgDn | Q or Ctrl+C to quit`;
  const frame = [title, "", ...lines.slice(offset, bottom)]
    .map((line, index) => `\x1b[${index + 1};1H${line}`).join("");
  process.stdout.write(`\x1b[2J${frame}\x1b[${height + 3};1H${footer}`);
}

function render() {
  lines = [];
  if (summary) {
    const populated = data.filter(({ count }) => count > 0n)
      .map(({ table, count }) => ({ table_name: table, record_count: count }));
    lines = populated.length ? tableLines(populated, columns(), false) : ["No tables contain records."];
  } else {
    for (const { table, count, rows } of data) {
      if (count === 0n && tableFilter.size === 0 && !billing) continue;
      if (lines.length) lines.push("");
      lines.push(`${cellText("table_name", table)} (${count})`);
      for (const line of tableLines(rows, columns())) lines.push(line);
    }
  }
  if (interactive) drawScreen();
  else console.log(["", title, "", ...lines].join("\n"));
}

function handleKey(_input, key) {
  switch (key.name) {
    case "q": stop.abort(); return;
    case "c": if (key.ctrl) stop.abort(); return;
    case "up": offset--; break;
    case "down": offset++; break;
    case "pageup": offset -= pageHeight(); break;
    case "pagedown": offset += pageHeight(); break;
    case "home": offset = 0; break;
    case "end": offset = lines.length; break;
    default: return;
  }
  drawScreen();
}

let previous;
try {
  if (interactive) {
    emitKeypressEvents(process.stdin);
    process.stdin.setRawMode(true);
    process.stdin.on("keypress", handleKey);
    process.stdout.on("resize", render);
    process.stdin.resume();
    process.stdout.write("\x1b[?1049h\x1b[?25l\x1b[?7l");
    drawScreen();
  }
  do {
    try {
      data = billing ? await readBilling() : await readDatabase();
      const snapshot = JSON.stringify(data, serialize);
      if (snapshot !== previous || previousError) {
        const emptyCount = data.filter(({ count }) => count === 0n).length;
        const count = data.reduce((total, item) => total + item.count, 0n);
        const time = new Date().toLocaleString("vi-VN", { timeZone: "Asia/Bangkok" });
        title = billing
          ? `${databaseLabel} | [${time}] Billing preview | ${billing.apartment}`
          : `${databaseLabel} | [${time}] ${data.length} tables | ${count} records | ${emptyCount} empty`;
        render();
        previous = snapshot;
      }
      previousError = undefined;
    } catch (error) {
      if (once) throw error;
      if (error.message !== previousError) {
        if (interactive) {
          title = `${databaseLabel} | Retrying: ${cellText("error", error.message)}`;
          drawScreen();
        } else console.error(error.message);
      }
      previousError = error.message;
    }
    if (!once && !stop.signal.aborted) {
      await delay(Number(process.env.BLUE_MOON_WATCH_INTERVAL) * 1_000, undefined, { signal: stop.signal });
    }
  } while (!once && !stop.signal.aborted);
} catch (error) {
  if (!stop.signal.aborted || error.name !== "AbortError") throw error;
} finally {
  if (interactive) {
    process.stdin.removeListener("keypress", handleKey);
    process.stdout.removeListener("resize", render);
    process.stdin.setRawMode(false);
    process.stdin.pause();
    process.stdout.write("\x1b[?7h\x1b[?25h\x1b[?1049l");
  }
  await prisma.$disconnect();
}
'@

$startedDatabase = $false
$previousUrl = $env:DATABASE_URL
$previousInterval = $env:BLUE_MOON_WATCH_INTERVAL
$previousOnce = $env:BLUE_MOON_WATCH_ONCE
$previousSummary = $env:BLUE_MOON_WATCH_SUMMARY
$previousTables = $env:BLUE_MOON_WATCH_TABLES
$previousBilling = $env:BLUE_MOON_WATCH_BILLING
$previousLabel = $env:BLUE_MOON_WATCH_LABEL
try {
    if ($ownsDatabase) {
        $dbImage = docker inspect $source --format '{{.Image}}'
        if ($LASTEXITCODE -ne 0) { throw 'Could not find the local PostgreSQL image.' }
        $container = "${ComposeProject}-watch-db"
        $previousPostgresPassword = $env:POSTGRES_PASSWORD
        $env:POSTGRES_PASSWORD = $settings.POSTGRES_PASSWORD
        try {
            docker run --rm --detach --name $container --publish "127.0.0.1:${Port}:5432" --mount "type=volume,source=$volume,target=/var/lib/postgresql" --env POSTGRES_PASSWORD --env POSTGRES_DB=blue_moon --env POSTGRES_USER=blue_moon $dbImage | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Could not start PostgreSQL on port $Port." }
            $startedDatabase = $true
        } finally {
            $env:POSTGRES_PASSWORD = $previousPostgresPassword
        }
    }

    $ready = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        docker exec $container pg_isready -q -h 127.0.0.1 -U blue_moon -d blue_moon
        if ($LASTEXITCODE -eq 0) { $ready = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $ready) { throw 'PostgreSQL did not become ready.' }

    $portsJson = docker inspect $container --format '{{json .NetworkSettings.Ports}}'
    if ($LASTEXITCODE -ne 0) { throw "Could not check the database endpoint for $container." }
    $bindings = @((ConvertFrom-Json -InputObject $portsJson).'5432/tcp')
    $binding = $bindings | Where-Object { $_.HostPort -eq [string]$Port } | Select-Object -First 1
    if (-not $binding) { $binding = $bindings | Select-Object -First 1 }
    $endpoint = if ($binding) { "$($binding.HostIp):$($binding.HostPort)" }
    $encodedPassword = [uri]::EscapeDataString($settings.POSTGRES_PASSWORD)
    $env:DATABASE_URL = "postgresql://blue_moon:${encodedPassword}@127.0.0.1:5432/blue_moon?application_name=$client"
    $env:BLUE_MOON_WATCH_INTERVAL = $IntervalSeconds
    $env:BLUE_MOON_WATCH_ONCE = if ($Once) { '1' } else { '0' }
    $env:BLUE_MOON_WATCH_SUMMARY = if ($Summary) { '1' } else { '0' }
    $env:BLUE_MOON_WATCH_TABLES = ConvertTo-Json -InputObject $Table -Compress
    $env:BLUE_MOON_WATCH_BILLING = if ($Billing) {
        ConvertTo-Json -InputObject @{ apartment = $Apartment.Trim().ToUpperInvariant(); period = $Period } -Compress
    } else { 'null' }
    $env:BLUE_MOON_WATCH_LABEL = if ($endpoint) { "Blue Moon $ComposeProject | $endpoint" } else { "Blue Moon $ComposeProject" }
    Write-Host "Blue Moon | $volume | $endpoint"
    $dockerArgs = @('run', '--rm', '--name', $client, '--log-driver', 'none', '--network', "container:$container",
        '--env', 'DATABASE_URL', '--env', 'BLUE_MOON_WATCH_INTERVAL', '--env', 'BLUE_MOON_WATCH_ONCE',
        '--env', 'BLUE_MOON_WATCH_SUMMARY', '--env', 'BLUE_MOON_WATCH_TABLES', '--env', 'BLUE_MOON_WATCH_BILLING', '--env', 'BLUE_MOON_WATCH_LABEL',
        '--workdir', '/app', '--entrypoint', 'node')
    if (-not $Once -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) {
        $scriptUrl = 'data:text/javascript;base64,' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($query))
        docker @dockerArgs -it $backendImage --import $scriptUrl --eval 0
    } else {
        $query | docker @dockerArgs -i $backendImage --input-type=module
    }
    if ($LASTEXITCODE -ne 0) { throw 'The Prisma watcher exited with an error.' }
} finally {
    $env:DATABASE_URL = $previousUrl
    $env:BLUE_MOON_WATCH_INTERVAL = $previousInterval
    $env:BLUE_MOON_WATCH_ONCE = $previousOnce
    $env:BLUE_MOON_WATCH_SUMMARY = $previousSummary
    $env:BLUE_MOON_WATCH_TABLES = $previousTables
    $env:BLUE_MOON_WATCH_BILLING = $previousBilling
    $env:BLUE_MOON_WATCH_LABEL = $previousLabel
    $runningClients = @(docker ps --filter "name=^/${client}$" --format '{{.Names}}')
    if ($runningClients -contains $client) {
        try { docker stop $client 2>$null | Out-Null }
        catch { if ($_.Exception.Message -notlike '*No such container*') { throw } }
    }
    if ($startedDatabase) { docker stop $container | Out-Null }
}
