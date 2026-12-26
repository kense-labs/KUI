// Deterministic client-side KAP v1 simulator for Kense Store (`/store/`).
// Mirrors every Pure-K app in `kense-labs/kstore` (`apps/*/*/src/main.k`) so developers
// and AI agents can invoke actions and run conformance vectors directly in the browser.

function parseCsvInts(raw) {
  if (typeof raw !== "string" || !raw || raw.length > 4096) return null;
  const parts = raw.split(",");
  if (parts.length === 0 || parts.length > 256) return null;
  const out = [];
  for (const part of parts) {
    const t = part.trim();
    if (!/^-?\d{1,12}$/.test(t)) return null;
    out.push(Number.parseInt(t, 10));
  }
  return out;
}

function parseSemver(v) {
  const m = /^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$/.exec(v);
  if (!m) return null;
  return [Number(m[1]), Number(m[2]), Number(m[3])];
}

function parseIpv4(raw) {
  const parts = raw.split(".");
  if (parts.length !== 4) return null;
  let acc = 0;
  for (const p of parts) {
    if (!/^(0|[1-9]\d{0,2})$/.test(p)) return null;
    const n = Number(p);
    if (n < 0 || n > 255) return null;
    acc = acc * 256 + n;
  }
  return acc;
}

function checkCronAtom(atom, lo, hi) {
  if (!atom) return false;
  const slashParts = atom.split("/");
  if (slashParts.length > 2) return false;
  if (slashParts.length === 2) {
    if (!/^\d{1,3}$/.test(slashParts[1])) return false;
    const step = Number(slashParts[1]);
    if (step <= 0 || step > hi) return false;
  }
  const base = slashParts[0];
  if (base === "*") return true;
  const dashParts = base.split("-");
  if (dashParts.length > 2) return false;
  if (dashParts.length === 2) {
    if (!/^\d{1,3}$/.test(dashParts[0]) || !/^\d{1,3}$/.test(dashParts[1])) return false;
    const a = Number(dashParts[0]);
    const b = Number(dashParts[1]);
    return a <= b && a >= lo && b <= hi;
  }
  if (!/^\d{1,3}$/.test(base)) return false;
  const v = Number(base);
  return v >= lo && v <= hi;
}

function executeAction(action, input) {
  if (!input || typeof input !== "object" || Array.isArray(input)) return null;
  switch (action) {
    case "office.word_stats": {
      if (typeof input.text !== "string") return null;
      const text = input.text;
      const chars = Array.from(text).length;
      const words = text.trim() ? text.trim().split(/\s+/).length : 0;
      const lines = text.length === 0 ? 0 : text.split("\n").length;
      const readMinutes = words === 0 ? 0 : Math.max(1, Math.floor((words + 199) / 200));
      return { chars, words, lines, readMinutes };
    }
    case "office.extract_actions": {
      if (typeof input.text !== "string") return null;
      const items = [];
      for (const rawLine of input.text.split("\n")) {
        const line = rawLine.replace(/\r$/, "").replace(/^[ \t]+/, "");
        if (line.startsWith("- [ ] ") && line.length > 6) {
          items.push(line.slice(6));
        } else if (line.startsWith("TODO:")) {
          const rest = line.slice(5).replace(/^ +/, "");
          if (rest.length > 0) items.push(rest);
        }
      }
      return { count: items.length, items: items.join("\n") };
    }
    case "sheet.aggregate": {
      const nums = parseCsvInts(input.values);
      if (!nums) return null;
      const sum = nums.reduce((a, b) => a + b, 0);
      return {
        count: nums.length,
        sum,
        min: Math.min(...nums),
        max: Math.max(...nums),
        avgInt: Math.trunc(sum / nums.length),
      };
    }
    case "sheet.tax_total": {
      const sub = input.subtotalCents;
      const bps = input.taxBps;
      if (typeof sub !== "number" || typeof bps !== "number" || !Number.isInteger(sub) || !Number.isInteger(bps)) return null;
      if (sub < 0 || sub > 1e11 || bps < 0 || bps > 10000) return null;
      const taxCents = Math.min(sub, Math.floor((sub * bps + 5000) / 10000));
      return { taxCents, totalCents: sub + taxCents };
    }
    case "chess.material": {
      if (typeof input.fen !== "string" || !input.fen || input.fen.length > 128) return null;
      const [board, sideToken = "w"] = input.fen.split(" ");
      const values = { P: 100, N: 320, B: 330, R: 500, Q: 900 };
      const ranks = board.split("/");
      let valid = ranks.length === 8 && (sideToken === "w" || sideToken === "b");
      let whiteScore = 0;
      let blackScore = 0;
      let wk = 0;
      let bk = 0;
      for (const r of ranks) {
        let files = 0;
        for (const ch of r) {
          if (ch >= "1" && ch <= "8") files += Number(ch);
          else if ("PNBRQK".includes(ch)) {
            files += 1;
            if (ch === "K") wk += 1;
            else whiteScore += values[ch];
          } else if ("pnbrqk".includes(ch)) {
            files += 1;
            if (ch === "k") bk += 1;
            else blackScore += values[ch.toUpperCase()];
          } else {
            valid = false;
          }
        }
        if (files !== 8) valid = false;
      }
      if (wk !== 1 || bk !== 1) valid = false;
      return {
        valid,
        whiteScore: valid ? whiteScore : 0,
        blackScore: valid ? blackScore : 0,
        balance: valid ? whiteScore - blackScore : 0,
        sideToMove: !valid ? "invalid" : sideToken === "w" ? "white" : "black",
      };
    }
    case "dice.roll": {
      const { count, sides, modifier, seed } = input;
      if (
        typeof count !== "number" || typeof sides !== "number" ||
        typeof modifier !== "number" || typeof seed !== "number" ||
        !Number.isInteger(count) || !Number.isInteger(sides) ||
        !Number.isInteger(modifier) || !Number.isInteger(seed)
      ) return null;
      if (count < 1 || count > 100 || sides < 2 || sides > 1000 || modifier < -1000 || modifier > 1000 || seed < 0 || seed > 2147483646) {
        return null;
      }
      let state = BigInt(seed);
      let total = modifier;
      for (let i = 0; i < count; i++) {
        state = (state * 1103515245n + 12345n) % 2147483647n;
        total += Number(state % BigInt(sides)) + 1;
      }
      return {
        total,
        minPossible: count + modifier,
        maxPossible: count * sides + modifier,
        seedNext: Number(state),
      };
    }
    case "text.upper": {
      if (typeof input.text !== "string") return null;
      return { text: input.text.replace(/[a-z]/g, (c) => c.toUpperCase()) };
    }
    case "text.slugify": {
      if (typeof input.text !== "string") return null;
      return {
        slug: input.text.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, ""),
      };
    }
    case "cron.validate": {
      if (typeof input.expr !== "string" || !input.expr || input.expr.length > 128) return null;
      const fields = input.expr.trim().split(/ +/).filter(Boolean);
      const bounds = [[0, 59], [0, 23], [1, 31], [1, 12], [0, 7]];
      let valid = fields.length === 5;
      if (valid) {
        for (let i = 0; i < 5; i++) {
          const [lo, hi] = bounds[i];
          if (!fields[i].split(",").every((atom) => checkCronAtom(atom, lo, hi))) {
            valid = false;
            break;
          }
        }
      }
      return { valid, fields: fields.length, isEveryMinute: valid && fields.every((f) => f === "*") };
    }
    case "finance.compound": {
      const { principalCents, rateBps, periods } = input;
      if (
        typeof principalCents !== "number" || typeof rateBps !== "number" || typeof periods !== "number" ||
        !Number.isInteger(principalCents) || !Number.isInteger(rateBps) || !Number.isInteger(periods)
      ) return null;
      if (principalCents < 0 || principalCents > 1e10 || rateBps < 0 || rateBps > 5000 || periods < 0 || periods > 120) return null;
      let bal = principalCents;
      for (let i = 0; i < periods; i++) bal += Math.floor((bal * rateBps + 5000) / 10000);
      return { finalCents: bal, interestCents: bal - principalCents };
    }
    case "finance.split_even": {
      const { totalCents, parts } = input;
      if (typeof totalCents !== "number" || typeof parts !== "number" || !Number.isInteger(totalCents) || !Number.isInteger(parts)) return null;
      if (totalCents < 0 || totalCents > 1e12 || parts < 1 || parts > 10000) return null;
      const baseCents = Math.floor(totalCents / parts);
      const remainderCents = totalCents % parts;
      return { baseCents, remainderCents, firstShareCents: baseCents + (remainderCents > 0 ? 1 : 0) };
    }
    case "risk.drawdown_bps": {
      const { peakCents, troughCents } = input;
      if (typeof peakCents !== "number" || typeof troughCents !== "number" || !Number.isInteger(peakCents) || !Number.isInteger(troughCents)) return null;
      if (peakCents < 1 || troughCents < 0 || troughCents > peakCents) return null;
      const drawdownBps = Math.min(10000, Math.floor(((peakCents - troughCents) * 10000) / peakCents));
      return { drawdownBps, breachLimit: drawdownBps >= 1000 };
    }
    case "risk.kelly_bps": {
      const { winProbBps, payoffBps } = input;
      if (typeof winProbBps !== "number" || typeof payoffBps !== "number" || !Number.isInteger(winProbBps) || !Number.isInteger(payoffBps)) return null;
      if (winProbBps < 0 || winProbBps > 10000 || payoffBps < 1 || payoffBps > 100000) return null;
      const raw = winProbBps - Math.trunc(((10000 - winProbBps) * 10000) / payoffBps);
      const kellyBps = Math.max(0, Math.min(10000, raw));
      return { kellyBps, halfKellyBps: Math.floor(kellyBps / 2) };
    }
    case "json.validate": {
      if (typeof input.payload !== "string") return null;
      const bytes = new TextEncoder().encode(input.payload).length;
      try {
        const parsed = JSON.parse(input.payload);
        const rootKind = parsed === null ? "null" : Array.isArray(parsed) ? "array" : typeof parsed;
        return { valid: true, bytes, rootKind };
      } catch {
        return { valid: false, bytes, rootKind: "invalid" };
      }
    }
    case "semver.compare": {
      if (typeof input.left !== "string" || typeof input.right !== "string") return null;
      const a = parseSemver(input.left);
      const b = parseSemver(input.right);
      if (!a || !b) return null;
      let order = 0;
      for (let i = 0; i < 3; i++) {
        if (a[i] < b[i]) { order = -1; break; }
        if (a[i] > b[i]) { order = 1; break; }
      }
      const compatible = a[0] === b[0] && (a[0] > 0 || a[1] === b[1]);
      return { order, compatible };
    }
    case "semver.bump": {
      if (typeof input.version !== "string" || typeof input.level !== "string") return null;
      const v = parseSemver(input.version);
      if (!v) return null;
      if (input.level === "major") return { next: `${v[0] + 1}.0.0` };
      if (input.level === "minor") return { next: `${v[0]}.${v[1] + 1}.0` };
      if (input.level === "patch") return { next: `${v[0]}.${v[1]}.${v[2] + 1}` };
      return null;
    }
    case "prompt.budget": {
      const { text, maxTokens } = input;
      if (typeof text !== "string" || typeof maxTokens !== "number" || !Number.isInteger(maxTokens) || maxTokens < 1) return null;
      const byteLen = new TextEncoder().encode(text).length;
      const estimatedTokens = byteLen === 0 ? 0 : Math.floor((byteLen + 3) / 4);
      const variableCount = (text.match(/\{\{[a-zA-Z0-9_]+\}\}/g) || []).length;
      return {
        estimatedTokens,
        withinBudget: estimatedTokens <= maxTokens,
        remainingTokens: Math.max(0, maxTokens - estimatedTokens),
        variableCount,
      };
    }
    case "kap.check_id": {
      if (typeof input.id !== "string" || typeof input.version !== "string") return null;
      const idValid = /^[a-z0-9][a-z0-9-]{0,23}$/.test(input.id);
      const versionValid = parseSemver(input.version) !== null;
      return { idValid, versionValid, compliant: idValid && versionValid };
    }
    case "csv.profile": {
      if (typeof input.csv !== "string") return null;
      const lines = input.csv.split("\n").map((l) => l.replace(/\r$/, "")).filter((l) => l.length > 0);
      const columns = lines.length > 0 ? lines[0].split(",").length : 0;
      const rectangular = lines.every((l) => l.split(",").length === columns);
      return { rows: lines.length, columns, dataRows: Math.max(0, lines.length - 1), rectangular };
    }
    case "stats.summary": {
      const nums = parseCsvInts(input.values);
      if (!nums) return null;
      const min = Math.min(...nums);
      const max = Math.max(...nums);
      const sum = nums.reduce((a, b) => a + b, 0);
      return { count: nums.length, min, max, range: max - min, meanInt: Math.trunc(sum / nums.length) };
    }
    case "security.check_digest": {
      if (typeof input.sha256 !== "string") return null;
      const lowercaseHex = input.sha256.length > 0 && /^[0-9a-f]+$/.test(input.sha256);
      return { valid: input.sha256.length === 64 && lowercaseHex, length: input.sha256.length, lowercaseHex };
    }
    case "security.password_score": {
      if (typeof input.password !== "string") return null;
      const p = input.password;
      let raw = 0;
      if (p.length >= 8) raw += 25;
      if (p.length >= 12) raw += 15;
      if (p.length >= 16) raw += 10;
      if (/[a-z]/.test(p)) raw += 10;
      if (/[A-Z]/.test(p)) raw += 15;
      if (/[0-9]/.test(p)) raw += 10;
      if (/[^a-zA-Z0-9\s]/.test(p)) raw += 15;
      const score = Math.max(0, Math.min(100, raw));
      return { score, strong: score >= 70, length: p.length };
    }
    case "net.ip_in_cidr": {
      if (typeof input.ip !== "string" || typeof input.cidr !== "string") return null;
      const ip = parseIpv4(input.ip);
      const [netStr, prefixStr] = input.cidr.split("/");
      const netIp = netStr ? parseIpv4(netStr) : null;
      const prefixOk = typeof prefixStr === "string" && /^(0|[1-9]\d?)$/.test(prefixStr) && Number(prefixStr) <= 32;
      if (ip === null || netIp === null || !prefixOk) {
        return { valid: false, matched: false, isPrivate: false };
      }
      const bits = Number(prefixStr);
      const div = 2 ** (32 - bits);
      const matched = bits === 0 || Math.floor(ip / div) === Math.floor(netIp / div);
      const a = Math.floor(ip / 16777216) % 256;
      const b = Math.floor(ip / 65536) % 256;
      const isPrivate = a === 10 || a === 127 || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168);
      return { valid: true, matched, isPrivate };
    }
    default:
      return null;
  }
}

export function simulateKapInvoke(action, input, requestId = 7) {
  const requestFrame = {
    protocol: "kense-os.kap.v1",
    requestId,
    method: "kap.invoke",
    params: { action, input },
  };
  const result = executeAction(action, input);
  if (!result) {
    return {
      ok: false,
      requestFrame,
      responseFrame: {
        protocol: "kense-os.kap.v1",
        requestId,
        ok: false,
        error: { code: "INVALID_INPUT", retryable: false },
      },
    };
  }
  return {
    ok: true,
    requestFrame,
    responseFrame: {
      protocol: "kense-os.kap.v1",
      requestId,
      ok: true,
      result,
    },
  };
}

export function verifyConformanceCase(tc) {
  const sim = simulateKapInvoke(tc.action, tc.input, 7);
  if (!sim.ok) return { passed: false, actual: sim.responseFrame };
  const expected = JSON.stringify(tc.output);
  const actual = JSON.stringify(sim.responseFrame.result);
  return { passed: expected === actual, actual: sim.responseFrame.result };
}
