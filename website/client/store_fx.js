// Interactive client runtime for the Kense App Store (`/store/`, `/en/store/`, and `/store/apps/<id>/`).
// Hosts KStore (`kense-labs/kstore`) applications with Rustyard-inspired search,
// category tiles, multi-tag popover, grid/table views, live KAP v1 Playground,
// interactive conformance runner, and monorepo scaffold generator.

import { simulateKapInvoke, verifyConformanceCase } from "./store_kap.js";

const PAGE_STEP = 24;

const ICON_PATHS = {
  briefcase: '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/><path d="M3 12h18"/>',
  "file-text": '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8Z"/><path d="M14 3v5h5M9 13h6M9 17h4"/>',
  table: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18M9 4v16M15 10v10"/>',
  gamepad: '<rect x="2.5" y="6.5" width="19" height="11" rx="4"/><path d="M7.5 10v4M5.5 12h4"/><circle cx="15.5" cy="11" r="1" fill="currentColor" stroke="none"/><circle cx="17.5" cy="13" r="1" fill="currentColor" stroke="none"/>',
  chess: '<path d="M8 20h8M9 17h6l-1-6 2-3-2-3-2 2-2-2-2 3 2 3-1 6Z"/>',
  dice: '<rect x="4" y="4" width="16" height="16" rx="3"/><circle cx="9" cy="9" r="1.2" fill="currentColor" stroke="none"/><circle cx="15" cy="9" r="1.2" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="9" cy="15" r="1.2" fill="currentColor" stroke="none"/><circle cx="15" cy="15" r="1.2" fill="currentColor" stroke="none"/>',
  wrench: '<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.1-3.1a5.5 5.5 0 0 1-7.4 7.4l-6.6 6.6a2.1 2.1 0 1 1-3-3l6.6-6.6a5.5 5.5 0 0 1 7.4-7.4Z"/>',
  clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
  type: '<path d="M5 7V5h14v2M12 5v14M9 19h6"/>',
  finance: '<path d="M3 17 9 11l4 4 8-8"/><path d="M16 7h5v5"/>',
  landmark: '<path d="M3 20h18M4 10h16M12 4 3 9h18ZM6 10v7M10 10v7M14 10v7M18 10v7"/>',
  "trending-up": '<path d="M3 17 9 11l4 4 8-8"/><path d="M15 7h6v6"/>',
  code: '<path d="m8 8-4 4 4 4M16 8l4 4-4 4M13.5 5.5l-3 13"/>',
  braces: '<path d="M8 4a2 2 0 0 0-2 2v4a2 2 0 0 1-2 2 2 2 0 0 1 2 2v4a2 2 0 0 0 2 2M16 4a2 2 0 0 1 2 2v4a2 2 0 0 0 2 2 2 2 0 0 0-2 2v4a2 2 0 0 1-2 2"/>',
  "git-branch": '<circle cx="6" cy="6" r="2.2"/><circle cx="18" cy="6" r="2.2"/><circle cx="6" cy="18" r="2.2"/><path d="M6 8.2v7.6M18 8.2c0 4.5-3.5 6.8-12 6.8"/>',
  sparkles: '<path d="m12 3 1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9Z"/><path d="M19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8Z"/>',
  cpu: '<rect x="7" y="7" width="10" height="10" rx="2"/><path d="M9 3v4M15 3v4M9 17v4M15 17v4M3 9h4M3 15h4M17 9h4M17 15h4"/>',
  chart: '<path d="M4 20h16"/><rect x="6" y="11" width="3" height="6" rx="1"/><rect x="11" y="7" width="3" height="10" rx="1"/><rect x="16" y="4" width="3" height="13" rx="1"/>',
  database: '<ellipse cx="12" cy="6" rx="7" ry="2.6"/><path d="M5 6v12c0 1.4 3.1 2.6 7 2.6s7-1.2 7-2.6V6M5 12c0 1.4 3.1 2.6 7 2.6s7-1.2 7-2.6"/>',
  "bar-chart": '<path d="M4 20h16"/><rect x="6" y="12" width="3" height="5" rx="1"/><rect x="11" y="8" width="3" height="9" rx="1"/><rect x="16" y="5" width="3" height="12" rx="1"/>',
  shield: '<path d="M12 3 5 6v6c0 4.5 3 7.8 7 9 4-1.2 7-4.5 7-9V6Z"/><path d="m9.5 12 1.8 1.8 3.5-3.8"/>',
  "shield-check": '<path d="M12 3 5 6v6c0 4.5 3 7.8 7 9 4-1.2 7-4.5 7-9V6Z"/><path d="m9 12 2 2 4-4"/>',
  network: '<rect x="9.5" y="3.5" width="5" height="4" rx="1"/><rect x="3.5" y="16.5" width="5" height="4" rx="1"/><rect x="15.5" y="16.5" width="5" height="4" rx="1"/><path d="M12 7.5V12M6 16.5V12h12v4.5"/>',
};

const KAP_RULES = [
  { id: "KAP-01", zh: "可发现", en: "Discoverable", descZh: "非空业务操作清单（capabilities.json），保留协议方法不计作业务操作。", descEn: "Non-empty declared business action list; reserved kap.* control frames excluded." },
  { id: "KAP-02", zh: "可理解", en: "Understandable", descZh: "完整标题、描述、封闭 JSON Schema 2020-12、错误码、类型化样例及人类/Agent 双指南。", descEn: "Titles, descriptions, closed JSON Schema 2020-12 subset, errors, examples, user & agent docs." },
  { id: "KAP-03", zh: "可执行", en: "Executable", descZh: "所有用户可见业务功能均支持直接语义调用，严禁坐标/截图/界面文本解析模拟。", descEn: "Direct semantic invocation for every user feature; zero coordinate clicking or screen scraping." },
  { id: "KAP-04", zh: "可观察", en: "Observable", descZh: "每次会话核验 kap.hello、kap.describe、kap.health、kap.state 与 kap.events。", descEn: "Per-invocation handshake checks identity, action set, health, state, and empty offline events." },
  { id: "KAP-05", zh: "可验证", en: "Verifiable", descZh: "每个功能绑定动作与 conformance.json 用例，真实返回值匹配 Schema 与期望输出。", descEn: "Every feature binds actions and executable conformance cases with exact schema/value assertions." },
  { id: "KAP-06", zh: "可控制", en: "Controllable", descZh: "强制限时、1 MiB 帧长、独立离线 KNix 进程与显式 kap.shutdown 关闭确认。", descEn: "Strict timeouts, 1 MiB frame cap, isolated offline KNix process, and explicit kap.shutdown." },
  { id: "KAP-07", zh: "已授权", en: "Authorized", descZh: "独立审核签发证书 + 本地信任策略 + 精确归档摘要的桌面审批，禁止静默绕过。", descEn: "Independent certification + local trust policy + desktop approval bound to full archive SHA-256." },
  { id: "KAP-08", zh: "可恢复", en: "Recoverable", descZh: "安装/升级失败不切换当前版本，保留上一版本摘要，回滚与恢复均重新核验。", descEn: "Atomic receipt swaps; rollback and restore re-run full signature and trust verification." },
  { id: "KAP-09", zh: "可追溯", en: "Traceable", descZh: "发布者 Ed25519 签名、独立审核证据摘要、本机认证回执与 CLI 请求 ID。", descEn: "Publisher Ed25519 signatures, reviewer evidence digests, HMAC receipts, and CLI request IDs." },
  { id: "KAP-10", zh: "兼容", en: "Compatible", descZh: "严格协议版本、包格式、CPU 架构与能力匹配，未知字段与未支持权限默认拒绝。", descEn: "Exact protocol/format/arch matching; unknown fields and unsupported permissions fail closed." },
];

const SUBSYSTEM_SWAPS = [
  { cat: "office", zh: "KOffice 办公协作", en: "KOffice Productivity" },
  { cat: "finance", zh: "KTrade 财务精算", en: "KTrade & Quant" },
  { cat: "dev", zh: "KHub & KPM 研发", en: "KHub & KPM Dev" },
  { cat: "ai", zh: "KAgent 智能体治理", en: "KAgent Workflows" },
  { cat: "security", zh: "Kfik 安全合规", en: "Kfik Security" },
  { cat: "data", zh: "离线数据剖析", en: "Offline Data Ops" },
  { cat: "tools", zh: "本地效率工具", en: "Local CLI Tools" },
  { cat: "games", zh: "KGame 规则引擎", en: "KGame Engines" },
];

function escHtml(val) {
  return String(val ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function fmtInline(val) {
  return escHtml(val).replace(/`([^`]+)`/g, "<code>$1</code>");
}

function loc(val, en) {
  if (!val) return "";
  if (typeof val === "string") return val;
  return en ? (val.en || val.zh || "") : (val.zh || val.en || "");
}

function appIconTile(icon, tone, sizeClass = "") {
  const path = ICON_PATHS[icon] || ICON_PATHS.code;
  const px = sizeClass === "ks-app-tile--lg" ? 24 : sizeClass === "ks-app-tile--sm" ? 16 : 19;
  const cls = sizeClass ? `ks-app-tile ${sizeClass}` : "ks-app-tile";
  return `<span class="${cls}" data-tone="${escHtml(tone || "blue")}" aria-hidden="true"><svg width="${px}" height="${px}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${path}</svg></span>`;
}

function copyMarkSvg() {
  return '<span class="kense-copy-mark" aria-hidden="true"><span class="kense-icon"><svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/></svg></span><span class="kense-icon kense-icon-check"><svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5 9.5 17 19 7.5"/></svg></span></span>';
}

function actionSampleInput(act) {
  if (Array.isArray(act?.examples) && act.examples[0]?.input !== undefined) return act.examples[0].input;
  if (act?.example !== undefined) return act.example;
  return {};
}

function buildInstallCommands(app) {
  const sample = app.actions?.[0];
  const sampleInput = actionSampleInput(sample);
  return {
    clone: `git clone git@github.com:kense-labs/kstore.git && cd kstore/${app.path}`,
    verify: `k verify src/main.k --solver builtin --stats && kense app validate build/${app.id}.kapp --json`,
    approval: `kense approval request build/${app.id}.kapp --json`,
    install: `kense app install build/${app.id}.kapp --json`,
    invoke: `kense app invoke ${app.id} ${sample?.id ?? "action"} --input '${JSON.stringify(sampleInput)}' --json`,
  };
}

function formatSimpleDoc(md) {
  const lines = String(md || "").trim().split(/\r?\n/);
  const blocks = [];
  let inCode = false;
  let codeLines = [];
  for (const raw of lines) {
    if (raw.trim().startsWith("```")) {
      if (inCode) {
        blocks.push(`<pre class="ks-code-block">${escHtml(codeLines.join("\n"))}</pre>`);
        codeLines = [];
        inCode = false;
      } else {
        inCode = true;
      }
      continue;
    }
    if (inCode) { codeLines.push(raw); continue; }
    const line = raw.trim();
    if (!line) continue;
    const inlineFmt = (s) => escHtml(s).replace(/`([^`]+)`/g, "<code>$1</code>");
    if (line.startsWith("### ")) blocks.push(`<h5 class="ks-doc-h">${inlineFmt(line.slice(4))}</h5>`);
    else if (line.startsWith("## ")) blocks.push(`<h4 class="ks-doc-h">${inlineFmt(line.slice(3))}</h4>`);
    else if (line.startsWith("# ")) blocks.push(`<h4 class="ks-doc-h">${inlineFmt(line.slice(2))}</h4>`);
    else if (line.startsWith("- ")) blocks.push(`<p class="ks-detail-docs">• ${inlineFmt(line.slice(2))}</p>`);
    else blocks.push(`<p class="ks-detail-docs">${inlineFmt(line)}</p>`);
  }
  if (inCode && codeLines.length) {
    blocks.push(`<pre class="ks-code-block">${escHtml(codeLines.join("\n"))}</pre>`);
  }
  return blocks.join("");
}

function normalizeCatalog(raw) {
  const categories = Array.isArray(raw?.categories) ? raw.categories : [];
  const apps = Array.isArray(raw?.apps) ? raw.apps : [];
  const catMap = new Map(categories.map((c) => [c.id, c]));
  const normalizedApps = apps.map((a) => {
    const cat = catMap.get(a.category);
    const contracts = a.runtime?.contracts || { requires: 0, ensures: 0, invariant: 0, total: 0 };
    const actions = Array.isArray(a.actions) ? a.actions : [];
    const conformance = Array.isArray(a.conformance) ? a.conformance : [];
    const features = Array.isArray(a.features) ? a.features : [];
    const schemas = a.schemas && typeof a.schemas === "object" ? a.schemas : {};
    return {
      ...a,
      actions,
      conformance,
      features,
      schemas,
      _cat: cat || { id: a.category, badgeColor: "blue", icon: a.icon || "code", name: { zh: a.category, en: a.category } },
      _contractsTotal: Number(contracts.total || 0),
      _actionsCount: actions.length,
      _conformanceCount: conformance.length || a.conformanceCount || actions.length,
      _offline: (a.runtime?.network || "none") === "none" && (!a.runtime?.permissions || a.runtime.permissions.length === 0),
      _searchHay: [
        a.id,
        a.category,
        a.subsystem,
        loc(a.name, false),
        loc(a.name, true),
        loc(a.tagline, false),
        loc(a.tagline, true),
        loc(a.description, false),
        loc(a.description, true),
        ...(Array.isArray(a.tags) ? a.tags : []),
        ...actions.map((act) => `${act.id || ""} ${act.title || ""}`),
      ].join(" ").toLowerCase(),
    };
  });
  return {
    repository: raw?.repository || "https://github.com/kense-labs/kstore",
    protocol: raw?.protocol || "kense-os.kap.v1",
    categories,
    catMap,
    apps: normalizedApps,
  };
}

// Shared 4-Tab App Detail Renderer (used in both `#ks-detail-modal` and `/store/apps/<id>/`)
function mountAppDetail(container, app, catalog, en, storePrefix, onNavigateApp) {
  const t = (zh, eng) => (en ? eng : zh);
  const repo = catalog.repository.replace(/\/+$/, "");
  const catName = loc(app._cat.name, en);
  const cmds = buildInstallCommands(app);
  const contracts = app.runtime?.contracts || { requires: 0, ensures: 0, invariant: 0, total: 0 };
  const permsText = (app.runtime?.permissions && app.runtime.permissions.length > 0)
    ? app.runtime.permissions.join(", ")
    : t("零外部权限（完全离线）", "Zero permissions (offline)");

  const firstAct = app.actions[0];
  let activeTab = "overview";
  let selectedActionId = firstAct?.id || "";

  const schemasHtml = app.actions.map((act) => {
    const inSchema = JSON.stringify(app.schemas[act.input] ?? {}, null, 2);
    const outSchema = JSON.stringify(app.schemas[act.output] ?? {}, null, 2);
    return `
      <div class="ks-action-row">
        <div class="ks-action-row-top">
          <div class="ks-action-id-wrap">
            <code class="ks-action-id">${escHtml(act.id)}</code>
            ${act.kind ? `<span class="ks-badge">${escHtml(act.kind)}</span>` : ""}
            ${act.execution ? `<span class="ks-badge">${escHtml(act.execution)}</span>` : ""}
            ${act.idempotency ? `<span class="ks-badge ks-badge--verified">${escHtml(act.idempotency)}</span>` : ""}
          </div>
          <span class="ks-card-id">${escHtml(act.title || "")}</span>
        </div>
        <p class="ks-action-title">${fmtInline(act.description || "")}</p>
        <div class="ks-schema-pair">
          <div>
            <p class="ks-action-out-lbl">Input · ${escHtml(act.input || "schema")}</p>
            <pre class="ks-code-block">${escHtml(inSchema)}</pre>
          </div>
          <div>
            <p class="ks-action-out-lbl">Output · ${escHtml(act.output || "schema")}</p>
            <pre class="ks-code-block">${escHtml(outSchema)}</pre>
          </div>
        </div>
      </div>
    `;
  }).join("");

  const conformanceRowsHtml = app.conformance.map((tc, i) => `
    <tr data-conf-row="${i}">
      <td class="ks-mono">${escHtml(tc.id)}</td>
      <td><span class="ks-badge">${escHtml(tc.action)}</span></td>
      <td class="ks-mono ks-cell-code">${escHtml(JSON.stringify(tc.input))}</td>
      <td class="ks-mono ks-cell-code">${escHtml(JSON.stringify(tc.output))}</td>
      <td><span class="ks-badge" data-conf-status="${i}">${t("待验证", "Pending")}</span></td>
    </tr>
  `).join("");

  const featuresHtml = app.features.map((f) => `
    <div class="ks-feature-row">
      <div>
        <strong>${escHtml(f.name)}</strong>
        <span class="ks-feature-gui">${escHtml(f.gui || "")}</span>
      </div>
      <div class="ks-detail-chips">
        ${(f.actions || []).map((a) => `<span class="ks-badge">${escHtml(a)}</span>`).join("")}
        ${(f.tests || []).map((tid) => `<span class="ks-badge ks-badge--verified">${escHtml(tid)}</span>`).join("")}
      </div>
    </div>
  `).join("");

  const step1Cmd = `${cmds.clone}\n${cmds.verify}`;
  const step2Cmd = `${cmds.approval}\n${cmds.install}\n${cmds.invoke}`;

  container.innerHTML = `
    <div class="ks-detail-head">
      ${appIconTile(app.icon || app._cat.icon, app._cat.badgeColor, "ks-app-tile--lg")}
      <div class="ks-detail-head-copy">
        <h2 id="ks-modal-title">${escHtml(loc(app.name, en))} <span class="ks-badge ks-badge--verified">k verify · KAP v1</span></h2>
        <p class="ks-detail-desc">${fmtInline(loc(app.description, en) || loc(app.tagline, en))}</p>
        <div class="ks-detail-chips">
          <span class="ks-badge">${escHtml(catName)}</span>
          <span class="ks-badge">v${escHtml(app.version)}</span>
          <span class="ks-badge">${escHtml(app.runtime?.language || "Pure-K")}</span>
          <span class="ks-badge">${escHtml(permsText)}</span>
          <span class="ks-badge">${escHtml(app.license || "Apache-2.0")}</span>
        </div>
      </div>
    </div>

    <div class="ks-detail-nav" role="tablist" data-detail-tabs>
      <button type="button" class="ks-detail-tab" role="tab" aria-selected="true" data-dtab="overview">${t("概览与安装", "Overview & Install")}</button>
      <button type="button" class="ks-detail-tab" role="tab" aria-selected="false" data-dtab="playground">${t("在线试跑与 Schema", "Playground & Schemas")} <span class="ks-tab-pill">${app._actionsCount}</span></button>
      <button type="button" class="ks-detail-tab" role="tab" aria-selected="false" data-dtab="conformance">${t("一致性测试", "Conformance")} <span class="ks-tab-pill">${app._conformanceCount}</span></button>
      <button type="button" class="ks-detail-tab" role="tab" aria-selected="false" data-dtab="docs">${t("人类与 Agent 文档", "User & Agent Docs")}</button>
    </div>

    <div class="ks-dtab-pane" data-dtab-pane="overview">
      <div class="ks-proof-grid">
        <div class="ks-proof-cell"><strong>${contracts.total}</strong><span>${t("形式化契约总数", "Formal contracts")}</span></div>
        <div class="ks-proof-cell"><strong>${contracts.requires} / ${contracts.ensures}</strong><span>requires / ensures</span></div>
        <div class="ks-proof-cell"><strong>${app._conformanceCount}</strong><span>${t("一致性测试向量", "Conformance cases")}</span></div>
        <div class="ks-proof-cell"><strong>${app.runtime?.loc || "—"}</strong><span>${t("纯 K 源码行数", "Pure-K LOC")}</span></div>
      </div>

      <div class="ks-detail-box">
        <div class="ks-detail-tabs">
          <span class="ks-box-label">${t("1. 拉取 KStore 并运行原生形式化验证", "1. Clone KStore & Run Formal Verification")}</span>
          <button type="button" class="ks-copy-btn" data-copy="${escHtml(step1Cmd)}" data-kind="command">${copyMarkSvg()}<span>${t("复制", "Copy")}</span></button>
        </div>
        <pre class="ks-code-block">${escHtml(step1Cmd)}</pre>
      </div>

      <div class="ks-detail-box">
        <div class="ks-detail-tabs">
          <span class="ks-box-label">${t("2. 桌面审批（KAP-07）、显式安装与语义调用", "2. Desktop Approval (KAP-07), Install & Invoke")}</span>
          <button type="button" class="ks-copy-btn" data-copy="${escHtml(step2Cmd)}" data-kind="command">${copyMarkSvg()}<span>${t("复制", "Copy")}</span></button>
        </div>
        <pre class="ks-code-block">${escHtml(step2Cmd)}</pre>
      </div>

      <div class="ks-detail-chips">
        <span class="ks-badge">${escHtml(app.subsystem || "Kense OS Subsystem")}</span>
        ${(app.tags || []).map((tg) => `<span class="ks-badge">#${escHtml(tg)}</span>`).join("")}
      </div>

      <div class="ks-detail-links">
        <button type="button" class="kense-pill kense-pill--solid" data-jump-playground>${t("在线试跑 KAP v1 动作 →", "Try in Live Playground →")}</button>
        <a class="kense-pill kense-pill--secondary" href="${escHtml(`${repo}/tree/main/${app.path}`)}" target="_blank" rel="noreferrer">${t("查看 KStore 源码 ↗", "View Source on GitHub ↗")}</a>
        <a class="kense-pill kense-pill--secondary" href="${escHtml(`${repo}/blob/main/${app.sourcePath}`)}" target="_blank" rel="noreferrer">src/main.k ↗</a>
      </div>
    </div>

    <div class="ks-dtab-pane" data-dtab-pane="playground" hidden>
      <div class="ks-playground" data-ks-playground>
        <div class="ks-detail-tabs">
          <div class="ks-pg-actions" data-pg-actions>
            ${app.actions.map((a, idx) => `<button type="button" class="ks-tab-btn" aria-selected="${idx === 0 ? "true" : "false"}" data-pg-action="${escHtml(a.id)}">${escHtml(a.id)}</button>`).join("")}
          </div>
          <span class="ks-badge ks-badge--verified">kense-os.kap.v1 · sync/offline</span>
        </div>
        <p class="ks-pg-desc" data-pg-desc>${fmtInline(firstAct?.description || "")}</p>
        <div class="ks-pg-grid">
          <div class="ks-pg-col">
            <div class="ks-detail-tabs">
              <label class="ks-box-label" for="ks-pg-input-${escHtml(app.id)}">${t("输入载荷 (JSON)", "Input Payload (JSON)")}</label>
              <button type="button" class="ks-copy-btn ks-run-btn" data-pg-run>▶ ${t("执行 kap.invoke", "Run kap.invoke")}</button>
            </div>
            <textarea id="ks-pg-input-${escHtml(app.id)}" class="ks-pg-textarea" rows="6" spellcheck="false" data-pg-input>${escHtml(JSON.stringify(actionSampleInput(firstAct), null, 2))}</textarea>
            <p class="ks-pg-err" data-pg-err hidden></p>
          </div>
          <div class="ks-pg-col">
            <div class="ks-detail-tabs">
              <span class="ks-box-label">${t("KAP v1 响应帧", "KAP v1 Response Frame")}</span>
              <span class="ks-badge ks-badge--verified" data-pg-status>ok: true</span>
            </div>
            <pre class="ks-code-block ks-pg-out" data-pg-output></pre>
          </div>
        </div>
        <div class="ks-detail-box" style="margin-top:4px">
          <div class="ks-detail-tabs">
            <span class="ks-box-label">${t("等效 Kense OS CLI 命令", "Equivalent Kense OS CLI")}</span>
            <button type="button" class="ks-copy-btn" data-pg-cli-copy data-copy="" data-kind="command">${copyMarkSvg()}<span>${t("复制", "Copy")}</span></button>
          </div>
          <pre class="ks-code-block ks-code-block--nowrap" data-pg-cli></pre>
        </div>
      </div>

      <div class="ks-detail-section">
        <h3>${t("已声明能力与封闭 JSON Schema 2020-12", "Declared Capabilities & Closed JSON Schemas")}</h3>
        <div class="ks-action-list">${schemasHtml}</div>
      </div>
    </div>

    <div class="ks-dtab-pane" data-dtab-pane="conformance" hidden>
      <div class="ks-detail-tabs">
        <span class="ks-box-label">${t("可执行一致性测试向量 (conformance.json)", "Executable Conformance Vectors (conformance.json)")}</span>
        <button type="button" class="ks-copy-btn ks-run-btn" data-run-conformance>▶ ${t("一键运行全部测试", "Run All Vectors")}</button>
      </div>
      <div class="ks-table-wrap">
        <table class="ks-table">
          <thead>
            <tr>
              <th>${t("用例 ID", "Case ID")}</th>
              <th>${t("动作", "Action")}</th>
              <th>${t("输入", "Input")}</th>
              <th>${t("期望输出", "Expected Output")}</th>
              <th>${t("结果", "Result")}</th>
            </tr>
          </thead>
          <tbody>${conformanceRowsHtml}</tbody>
        </table>
      </div>
      ${featuresHtml ? `<div class="ks-detail-section"><h3>${t("功能可追溯映射 (features.json)", "Feature Traceability (features.json)")}</h3><div class="ks-feature-list">${featuresHtml}</div></div>` : ""}
    </div>

    <div class="ks-dtab-pane" data-dtab-pane="docs" hidden>
      <div class="ks-detail-tabs">
        <div class="ks-tab-group" role="tablist">
          ${app.docs?.user ? `<button type="button" class="ks-tab-btn" role="tab" aria-selected="true" data-doc-tab="user">${t("人类指南 (user.md)", "User Guide (user.md)")}</button>` : ""}
          ${app.docs?.agent ? `<button type="button" class="ks-tab-btn" role="tab" aria-selected="${app.docs?.user ? "false" : "true"}" data-doc-tab="agent">${t("智能体协议 (agent.md)", "Agent Guide (agent.md)")}</button>` : ""}
        </div>
      </div>
      <div class="ks-doc-pane" data-ks-doc-pane>${formatSimpleDoc(app.docs?.user || app.docs?.agent || "")}</div>
    </div>
  `;

  function switchTab(next) {
    activeTab = next;
    container.querySelectorAll("[data-dtab]").forEach((b) => b.setAttribute("aria-selected", b.dataset.dtab === activeTab ? "true" : "false"));
    container.querySelectorAll("[data-dtab-pane]").forEach((p) => { p.hidden = p.dataset.dtabPane !== activeTab; });
  }

  container.querySelectorAll("[data-dtab]").forEach((btn) => {
    btn.addEventListener("click", () => switchTab(btn.dataset.dtab));
  });
  container.querySelector("[data-jump-playground]")?.addEventListener("click", () => switchTab("playground"));

  // Playground Wiring
  const pgInput = container.querySelector("[data-pg-input]");
  const pgOut = container.querySelector("[data-pg-output]");
  const pgStatus = container.querySelector("[data-pg-status]");
  const pgErr = container.querySelector("[data-pg-err]");
  const pgDesc = container.querySelector("[data-pg-desc]");
  const pgCli = container.querySelector("[data-pg-cli]");
  const pgCliCopy = container.querySelector("[data-pg-cli-copy]");

  function runPlayground() {
    if (!pgInput || !pgOut) return;
    let parsed;
    try {
      parsed = JSON.parse(pgInput.value);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        throw new Error(t("输入必须是 JSON 对象", "Input must be a JSON object"));
      }
      if (pgErr) pgErr.hidden = true;
    } catch (err) {
      if (pgErr) { pgErr.textContent = err.message; pgErr.hidden = false; }
      return;
    }
    const sim = simulateKapInvoke(selectedActionId, parsed, 7);
    pgOut.textContent = JSON.stringify(sim.responseFrame, null, 2);
    if (pgStatus) {
      pgStatus.textContent = sim.ok ? "ok: true" : "INVALID_INPUT";
      pgStatus.className = sim.ok ? "ks-badge ks-badge--verified" : "ks-badge ks-badge--danger";
    }
    const cli = `kense app invoke ${app.id} ${selectedActionId} --input '${JSON.stringify(parsed)}' --json`;
    if (pgCli) pgCli.textContent = cli;
    if (pgCliCopy) pgCliCopy.setAttribute("data-copy", cli);
  }

  container.querySelectorAll("[data-pg-action]").forEach((btn) => {
    btn.addEventListener("click", () => {
      selectedActionId = btn.dataset.pgAction;
      container.querySelectorAll("[data-pg-action]").forEach((b) => b.setAttribute("aria-selected", b === btn ? "true" : "false"));
      const act = app.actions.find((a) => a.id === selectedActionId);
      if (pgDesc) pgDesc.innerHTML = fmtInline(act?.description || "");
      if (pgInput) pgInput.value = JSON.stringify(actionSampleInput(act), null, 2);
      runPlayground();
    });
  });
  container.querySelector("[data-pg-run]")?.addEventListener("click", runPlayground);
  if (firstAct) runPlayground();

  // Conformance Vector Live Runner
  const runConfBtn = container.querySelector("[data-run-conformance]");
  runConfBtn?.addEventListener("click", () => {
    let passed = 0;
    app.conformance.forEach((tc, i) => {
      const res = verifyConformanceCase(tc);
      if (res.passed) passed += 1;
      const badge = container.querySelector(`[data-conf-status="${i}"]`);
      if (badge) {
        badge.textContent = res.passed ? "PASS" : "FAIL";
        badge.className = res.passed ? "ks-badge ks-badge--verified" : "ks-badge ks-badge--danger";
      }
    });
    runConfBtn.textContent = `✓ ${passed}/${app.conformance.length} PASS`;
  });

  // Docs Tabs
  const docPane = container.querySelector("[data-ks-doc-pane]");
  container.querySelectorAll("[data-doc-tab]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const key = btn.dataset.docTab;
      container.querySelectorAll("[data-doc-tab]").forEach((b) => b.setAttribute("aria-selected", b === btn ? "true" : "false"));
      if (docPane) docPane.innerHTML = formatSimpleDoc(key === "agent" ? (app.docs?.agent || "") : (app.docs?.user || ""));
    });
  });

  if (onNavigateApp) {
    container.querySelectorAll("[data-open-app]").forEach((el) => {
      el.addEventListener("click", (e) => {
        e.preventDefault();
        onNavigateApp(el.dataset.openApp);
      });
    });
  }
}

export function initStoreFx() {
  const root = document.querySelector("[data-kstore-root]");
  if (!root || root.hasAttribute("data-kstore-bound")) return;
  root.setAttribute("data-kstore-bound", "");

  const en = root.dataset.lang === "en" || document.documentElement.lang?.startsWith("en");
  const mode = root.dataset.mode || "index";
  const storePrefix = root.dataset.storePrefix || (en ? "/en/store" : "/store");
  const t = (zh, eng) => (en ? eng : zh);

  const inlineEl = document.getElementById("kstore-catalog-data");
  let initialRaw = null;
  if (inlineEl) {
    try { initialRaw = JSON.parse(inlineEl.textContent || "{}"); } catch {}
  }
  let catalog = normalizeCatalog(initialRaw || { categories: [], apps: [] });

  // =========================================================================
  // Mode A: Standalone Per-App Detail Page (`/store/apps/<id>/`)
  // =========================================================================
  if (mode === "detail") {
    const targetId = root.dataset.appId || "";
    const crumbEl = root.querySelector("[data-ks-standalone-crumb]");
    const bodyEl = root.querySelector("[data-ks-standalone-body]");
    const relSec = root.querySelector("[data-ks-related]");
    const relGrid = root.querySelector("[data-ks-related-grid]");

    function renderStandalone() {
      const app = catalog.apps.find((a) => a.id === targetId);
      if (!app || !bodyEl) {
        if (bodyEl) {
          bodyEl.innerHTML = `<div class="ks-empty"><h3>${t("未找到该应用", "Application not found")}</h3><p>${escHtml(targetId)}</p><a class="kense-pill kense-pill--solid" href="${escHtml(storePrefix)}/#apps">${t("返回应用商店", "Back to Store")}</a></div>`;
        }
        return;
      }
      document.title = `${loc(app.name, en)} · ${t("Kense 应用商店", "Kense Store")}`;
      if (crumbEl) {
        crumbEl.innerHTML = `<a href="${escHtml(storePrefix)}/#apps">${t("商店", "Store")}</a><span>/</span><a href="${escHtml(storePrefix)}/?category=${encodeURIComponent(app.category)}#apps">${escHtml(loc(app._cat.name, en))}</a><span>/</span><strong>${escHtml(loc(app.name, en))}</strong>`;
      }
      mountAppDetail(bodyEl, app, catalog, en, storePrefix, null);

      const peers = catalog.apps.filter((a) => a.category === app.category && a.id !== app.id);
      if (relSec && relGrid && peers.length > 0) {
        relSec.hidden = false;
        relGrid.innerHTML = peers.map((p) => `
          <a class="ks-card" href="${escHtml(`${storePrefix}/apps/${encodeURIComponent(p.id)}/`)}">
            <div class="ks-card-top">
              ${appIconTile(p.icon || p._cat.icon, p._cat.badgeColor)}
              <div class="ks-card-badges"><span class="ks-badge ks-badge--verified">k verify · ${p._contractsTotal}</span></div>
            </div>
            <div class="ks-card-body">
              <div class="ks-card-title-row"><strong class="ks-card-name">${escHtml(loc(p.name, en))}</strong><span class="ks-card-id">${escHtml(p.id)}</span></div>
              <p class="ks-card-desc">${escHtml(loc(p.tagline, en))}</p>
            </div>
          </a>
        `).join("");
      }
    }
    renderStandalone();
    return;
  }

  // =========================================================================
  // Mode B: Store Index Page (`/store/` & `/en/store/`)
  // =========================================================================
  const state = {
    query: "",
    category: "",
    profile: "all",
    tags: new Set(),
    sort: "suggested",
    view: "grid",
    limit: PAGE_STEP,
    submitCat: "office",
    submitId: "my-kap-app",
  };

  try {
    const sp = new URLSearchParams(location.search);
    if (sp.get("q")) state.query = sp.get("q").trim();
    if (sp.get("category")) state.category = sp.get("category").trim();
    if (sp.get("sort")) state.sort = sp.get("sort").trim();
    if (sp.get("view") === "table") state.view = "table";
  } catch {}

  const heroForm = root.querySelector("[data-ks-hero-search]");
  const heroInput = document.getElementById("ks-hero-q");
  const suggestList = document.getElementById("ks-suggest");
  const filterForm = root.querySelector("[data-ks-filter-form]");
  const filterInput = document.getElementById("ks-filter");
  const profileWrap = root.querySelector("[data-ks-profiles]");
  const featsWrap = root.querySelector("[data-ks-feats]");
  const featsBtn = document.getElementById("ks-feats-btn");
  const featsCount = document.getElementById("ks-feats-n");
  const featsPanel = document.getElementById("ks-feats-panel");
  const featsFind = document.getElementById("ks-feats-find");
  const featsList = root.querySelector("[data-ks-feats-list]");
  const sortSelect = document.getElementById("ks-sort");
  const viewSwitch = root.querySelector("[data-ks-view-switch]");
  const catsWrap = root.querySelector("[data-ks-cats]");
  const pickedWrap = document.getElementById("ks-picked");
  const countEl = document.getElementById("ks-count");
  const resetAllBtn = document.getElementById("ks-reset-all");
  const gridEl = document.getElementById("ks-grid");
  const tableWrap = document.getElementById("ks-table-wrap");
  const moreBtn = document.getElementById("ks-more");
  const emptyEl = document.getElementById("ks-empty");
  const picksEl = root.querySelector("[data-ks-picks]");
  const swapsEl = root.querySelector("[data-ks-swaps]");
  const rankVerifiedEl = root.querySelector("[data-ks-rank-verified]");
  const rankActionsEl = root.querySelector("[data-ks-rank-actions]");
  const modal = document.getElementById("ks-detail-modal");
  const modalCrumb = root.querySelector("[data-ks-modal-crumb]");
  const modalPermalink = root.querySelector("[data-ks-modal-permalink]");
  const modalBody = root.querySelector("[data-ks-modal-body]");

  if (filterInput && state.query) filterInput.value = state.query;
  if (heroInput && state.query) heroInput.value = state.query;
  if (sortSelect && ["suggested", "contracts", "actions", "conformance", "name"].includes(state.sort)) {
    sortSelect.value = state.sort;
  }

  function syncUrl() {
    try {
      const url = new URL(location.href);
      if (state.query) url.searchParams.set("q", state.query); else url.searchParams.delete("q");
      if (state.category) url.searchParams.set("category", state.category); else url.searchParams.delete("category");
      if (state.sort && state.sort !== "suggested") url.searchParams.set("sort", state.sort); else url.searchParams.delete("sort");
      if (state.view === "table") url.searchParams.set("view", "table"); else url.searchParams.delete("view");
      history.replaceState(null, "", url.pathname + url.search + url.hash);
    } catch {}
  }

  // Quick-Install Segmented Panel (`#cli`)
  const installPanel = root.querySelector("[data-ks-install-panel]");
  if (installPanel) {
    const installPre = installPanel.querySelector("[data-ks-install-pre]");
    const installNote = installPanel.querySelector("[data-ks-install-note]");
    const installCopy = installPanel.querySelector("[data-ks-install-copy]");
    const presets = {
      kense: {
        cmd: `kense approval request build/brief-kit.kapp --json\nkense app install build/brief-kit.kapp --json\nkense app invoke brief-kit office.word_stats --input '{"text":"Ship KAP v1"}' --json`,
        note: t("通过 KAP-07 完整归档摘要审批后，直接以强类型 JSON 调用离线沙箱应用。", "Explicit archive SHA-256 desktop approval (KAP-07), followed by typed JSON invocation."),
      },
      source: {
        cmd: `git clone git@github.com:kense-labs/kstore.git\ncd kstore && make check`,
        note: t("本地一键运行全部 16 款应用的 k verify 形式化证明与 KAP v1 一致性测试。", "Builds every Pure-K app locally, proves all formal contracts, and runs all conformance vectors."),
      },
      agent: {
        cmd: `echo '{"protocol":"kense-os.kap.v1","requestId":7,"method":"kap.invoke","params":{"action":"finance.compound","input":{"principalCents":100000,"rateBps":500,"periods":12}}}' | ./build/ledger-math`,
        note: t("零屏幕抓取：Claude / KCode / KAgent 直接经标准输入输出发送 KAP v1 JSONL 帧。", "Zero screen scraping: coding agents invoke KAP v1 JSONL frames directly over stdin/stdout."),
      },
      api: {
        cmd: `curl -sSL https://kense-labs.github.io/assets/kstore-catalog.json | jq '.apps[] | {id, category, actions: [.actions[].id]}'`,
        note: t("机器可读目录索引与 KStore 构建产物自动保持同步，供桌面端与智能体发现能力。", "Machine-readable catalog index synced automatically from KStore builds for agents and clients."),
      },
    };
    const setInstallTab = (key) => {
      const p = presets[key] || presets.kense;
      installPanel.querySelectorAll("[data-install-tab]").forEach((b) => b.setAttribute("aria-selected", b.dataset.installTab === key ? "true" : "false"));
      if (installPre) installPre.textContent = p.cmd;
      if (installNote) installNote.textContent = p.note;
      if (installCopy) installCopy.setAttribute("data-copy", p.cmd);
    };
    installPanel.querySelectorAll("[data-install-tab]").forEach((b) => {
      b.addEventListener("click", () => setInstallTab(b.dataset.installTab));
    });
    setInstallTab("kense");
  }

  // Protocol & Interactive Submit Scaffold Builder (`#protocol` / `#submit`)
  const protoTabs = root.querySelector("[data-ks-proto-tabs]");
  protoTabs?.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("[data-proto-tab]");
    if (!btn) return;
    const key = btn.dataset.protoTab;
    protoTabs.querySelectorAll("[data-proto-tab]").forEach((b) => b.setAttribute("aria-selected", b === btn ? "true" : "false"));
    root.querySelectorAll("[data-proto-panel]").forEach((p) => { p.hidden = p.dataset.protoPanel !== key; });
  });

  const rulesWrap = root.querySelector("[data-ks-rules-table]");
  if (rulesWrap) {
    rulesWrap.innerHTML = `
      <table class="ks-table">
        <thead><tr><th>${t("规则", "Rule")}</th><th>${t("原则", "Requirement")}</th><th>${t("Kense OS 子系统执行方式", "Enforcement in Kense OS Subsystem")}</th></tr></thead>
        <tbody>
          ${KAP_RULES.map((r) => `
            <tr>
              <td class="ks-mono"><strong>${r.id}</strong></td>
              <td><span class="ks-badge">${escHtml(t(r.zh, r.en))}</span></td>
              <td>${escHtml(t(r.descZh, r.descEn))}</td>
            </tr>
          `).join("")}
        </tbody>
      </table>
    `;
  }

  const submitCatsEl = root.querySelector("[data-ks-submit-cats]");
  const submitIdInput = document.getElementById("ks-submit-id");
  const submitStatusEl = root.querySelector("[data-ks-submit-status]");
  const submitCmdEl = root.querySelector("[data-ks-submit-cmd]");
  const submitCmdCopy = root.querySelector("[data-ks-submit-cmd-copy]");
  const submitJsonEl = root.querySelector("[data-ks-submit-json]");
  const submitJsonCopy = root.querySelector("[data-ks-submit-json-copy]");
  const submitMetaLbl = root.querySelector("[data-ks-submit-meta-label]");

  function renderSubmitBuilder() {
    const safeId = (state.submitId || "").trim().toLowerCase().replace(/[^a-z0-9-]/g, "-") || "my-kap-app";
    const valid = /^[a-z0-9][a-z0-9-]{0,23}$/.test(safeId);
    const cat = catalog.catMap.get(state.submitCat) || catalog.categories[0] || { id: "office", icon: "briefcase" };
    if (submitStatusEl) {
      submitStatusEl.textContent = valid ? `apps/${cat.id}/${safeId}/` : t("ID 须匹配 ^[a-z0-9][a-z0-9-]{0,23}$", "Invalid KAP ID");
      submitStatusEl.className = valid ? "ks-badge ks-badge--verified" : "ks-badge ks-badge--danger";
    }
    const cmd = `git clone git@github.com:kense-labs/kstore.git\ncd kstore\nmkdir -p apps/${cat.id}/${safeId}/{src,package/schemas,package/tests,package/docs}\n\n# Verify formal contracts, build Pure-K binary & check KAP v1 conformance\nmake check`;
    const meta = JSON.stringify({
      schema: "kense-store.app-meta.v1",
      id: safeId,
      category: cat.id,
      featured: false,
      icon: cat.icon || "code",
      subsystem: "Kense OS Subsystem",
      tags: [cat.id, "kap-v1", "pure-k"],
      maintainer: "your-github-handle",
      license: "Apache-2.0",
      status: "verified",
      name: { zh: "应用中文名", en: "Application Title" },
      tagline: { zh: "一句话说明应用价值", en: "One-line summary for humans and agents" },
      description: { zh: "详细说明能力边界与运行保证。", en: "Detailed description of capabilities and runtime guarantees." },
    }, null, 2);
    if (submitCmdEl) submitCmdEl.textContent = cmd;
    if (submitCmdCopy) submitCmdCopy.setAttribute("data-copy", cmd);
    if (submitJsonEl) submitJsonEl.textContent = meta;
    if (submitJsonCopy) submitJsonCopy.setAttribute("data-copy", meta);
    if (submitMetaLbl) submitMetaLbl.textContent = `2. apps/${cat.id}/${safeId}/store.json`;
  }

  submitIdInput?.addEventListener("input", () => {
    state.submitId = submitIdInput.value;
    renderSubmitBuilder();
  });

  function updateStatsAndShelves() {
    const totalApps = catalog.apps.length;
    const totalCats = catalog.categories.length;
    const totalActions = catalog.apps.reduce((s, a) => s + a._actionsCount, 0);
    const totalConf = catalog.apps.reduce((s, a) => s + a._conformanceCount, 0);
    const totalContracts = catalog.apps.reduce((s, a) => s + a._contractsTotal, 0);

    const setStat = (k, v) => {
      const el = root.querySelector(`[data-ks-stat="${k}"]`);
      if (el) el.textContent = String(v);
    };
    setStat("apps", totalApps);
    setStat("categories", totalCats);
    setStat("actions", totalActions);
    setStat("conformance", totalConf);
    setStat("contracts", totalContracts);

    const browseLbl = root.querySelector("[data-ks-browse-label]");
    if (browseLbl) browseLbl.textContent = t(`浏览全部 ${totalApps} 款应用`, `Browse all ${totalApps} apps`);
    const seeAll = root.querySelector("[data-ks-see-all]");
    if (seeAll) seeAll.textContent = t(`查看全部 ${totalApps} 款 →`, `See all ${totalApps} →`);

    if (picksEl) {
      const picks = [...catalog.apps]
        .sort((a, b) => (b.featured ? 1 : 0) - (a.featured ? 1 : 0) || b._contractsTotal - a._contractsTotal)
        .slice(0, 6);
      picksEl.innerHTML = picks.map((a) => `
        <li>
          <button type="button" class="ks-pick-btn" data-open-app="${escHtml(a.id)}">
            ${appIconTile(a.icon || a._cat.icon, a._cat.badgeColor, "ks-app-tile--sm")}
            <span class="ks-pick-copy">
              <strong>${escHtml(loc(a.name, en))}</strong>
              <span>${escHtml(loc(a._cat.name, en))} · ${escHtml(a.id)}</span>
            </span>
          </button>
        </li>
      `).join("");
    }

    // Subsystem Swaps Matrix (mirrors Rustyard `#swaps`)
    if (swapsEl) {
      swapsEl.innerHTML = SUBSYSTEM_SWAPS.map((sw) => {
        const cat = catalog.catMap.get(sw.cat);
        const matched = catalog.apps.filter((a) => a.category === sw.cat);
        if (!cat || !matched.length) return "";
        return `
          <button type="button" class="ks-swap-card" data-jump-cat="${escHtml(sw.cat)}">
            <span class="ks-swap-head"><strong>${escHtml(t(sw.zh, sw.en))}</strong><span class="ks-swap-arrow" aria-hidden="true">→</span></span>
            <span class="ks-swap-apps">
              ${appIconTile(cat.icon, cat.badgeColor, "ks-app-tile--sm")}
              <span class="ks-swap-names">${matched.map((a) => escHtml(loc(a.name, en))).join(" · ")}</span>
            </span>
          </button>
        `;
      }).join("");
    }

    if (rankVerifiedEl) {
      const topV = [...catalog.apps]
        .sort((a, b) => b._contractsTotal - a._contractsTotal || b._conformanceCount - a._conformanceCount)
        .slice(0, 5);
      rankVerifiedEl.innerHTML = topV.map((a, idx) => `
        <li>
          <button type="button" class="ks-rank-btn" data-open-app="${escHtml(a.id)}">
            <span class="ks-rank-num">${idx + 1}</span>
            ${appIconTile(a.icon || a._cat.icon, a._cat.badgeColor, "ks-app-tile--sm")}
            <span class="ks-rank-copy">
              <strong>${escHtml(loc(a.name, en))}</strong>
              <span>${escHtml(loc(a.tagline, en))}</span>
            </span>
            <span class="ks-rank-metric">${a._contractsTotal} ${t("契约", "proofs")}</span>
          </button>
        </li>
      `).join("");
    }

    if (rankActionsEl) {
      const topA = [...catalog.apps]
        .sort((a, b) => b._actionsCount - a._actionsCount || b._conformanceCount - a._conformanceCount || (b.featured ? 1 : 0) - (a.featured ? 1 : 0))
        .slice(0, 5);
      rankActionsEl.innerHTML = topA.map((a, idx) => `
        <li>
          <button type="button" class="ks-rank-btn" data-open-app="${escHtml(a.id)}">
            <span class="ks-rank-num">${idx + 1}</span>
            ${appIconTile(a.icon || a._cat.icon, a._cat.badgeColor, "ks-app-tile--sm")}
            <span class="ks-rank-copy">
              <strong>${escHtml(loc(a.name, en))}</strong>
              <span>v${escHtml(a.version)} · ${a._conformanceCount} ${t("用例", "tests")}</span>
            </span>
            <span class="ks-rank-metric">${a._actionsCount} ${t("动作", "actions")}</span>
          </button>
        </li>
      `).join("");
    }

    if (submitCatsEl) {
      submitCatsEl.innerHTML = catalog.categories.map((cat) => `
        <button type="button" class="ks-tab-btn" aria-selected="${state.submitCat === cat.id ? "true" : "false"}" data-submit-cat="${escHtml(cat.id)}">${escHtml(loc(cat.name, en))}</button>
      `).join("");
      renderSubmitBuilder();
    }
  }

  submitCatsEl?.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("[data-submit-cat]");
    if (!btn) return;
    state.submitCat = btn.dataset.submitCat;
    submitCatsEl.querySelectorAll("[data-submit-cat]").forEach((b) => b.setAttribute("aria-selected", b === btn ? "true" : "false"));
    renderSubmitBuilder();
  });

  function renderCategoryTiles() {
    if (!catsWrap) return;
    const total = catalog.apps.length;
    const allTile = `
      <button type="button" class="ks-cat-tile" data-category="" aria-pressed="${state.category === "" ? "true" : "false"}">
        <strong><span class="ks-cat-dot" aria-hidden="true"></span>${t("全部应用", "All apps")}</strong>
        <span>${t(`${total} 个应用`, `${total} apps`)}</span>
      </button>
    `;
    const tiles = catalog.categories.map((cat) => {
      const n = catalog.apps.filter((a) => a.category === cat.id).length;
      const pressed = state.category === cat.id ? "true" : "false";
      return `
        <button type="button" class="ks-cat-tile" data-category="${escHtml(cat.id)}" aria-pressed="${pressed}">
          <strong><span class="ks-cat-dot" style="--ks-tile-accent:var(--ks-cat-${escHtml(cat.badgeColor || "blue")})" aria-hidden="true"></span>${escHtml(loc(cat.name, en))}</strong>
          <span>${t(`${n} 个应用`, `${n} apps`)}</span>
        </button>
      `;
    }).join("");
    catsWrap.innerHTML = allTile + tiles;
  }

  function renderTagOptions(filterText = "") {
    if (!featsList) return;
    const counts = new Map();
    for (const a of catalog.apps) {
      for (const tg of (a.tags || [])) counts.set(tg, (counts.get(tg) || 0) + 1);
    }
    const q = filterText.trim().toLowerCase();
    const sorted = [...counts.entries()]
      .filter(([tg]) => !q || tg.toLowerCase().includes(q))
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));

    featsList.innerHTML = sorted.map(([tg, n]) => `
      <label class="ks-feat-opt">
        <input type="checkbox" value="${escHtml(tg)}" ${state.tags.has(tg) ? "checked" : ""}>
        <span class="ks-feat-name">#${escHtml(tg)}</span>
        <span class="ks-feat-n">${n}</span>
      </label>
    `).join("");

    if (featsCount) {
      featsCount.textContent = String(state.tags.size);
      featsCount.hidden = state.tags.size === 0;
    }
  }

  function renderPickedTags() {
    if (!pickedWrap) return;
    if (state.tags.size === 0) {
      pickedWrap.hidden = true;
      pickedWrap.innerHTML = "";
      return;
    }
    pickedWrap.hidden = false;
    pickedWrap.innerHTML = [...state.tags].map((tg) => `
      <button type="button" class="ks-picked-chip" data-remove-tag="${escHtml(tg)}" title="${t("移除标签", "Remove tag")}">
        <span>#${escHtml(tg)}</span><span aria-hidden="true">×</span>
      </button>
    `).join("");
  }

  function getFilteredApps() {
    const q = state.query.trim().toLowerCase();
    const terms = q ? q.split(/\s+/).filter(Boolean) : [];
    const matched = catalog.apps.filter((a) => {
      if (state.category && a.category !== state.category) return false;
      if (state.profile === "featured" && !a.featured) return false;
      if (state.profile === "offline" && !a._offline) return false;
      if (state.profile === "multi-action" && a._actionsCount < 2) return false;
      if (state.tags.size > 0) {
        const set = new Set(a.tags || []);
        for (const tg of state.tags) if (!set.has(tg)) return false;
      }
      if (terms.length > 0 && !terms.every((w) => a._searchHay.includes(w))) return false;
      return true;
    });

    matched.sort((a, b) => {
      if (state.sort === "contracts") return b._contractsTotal - a._contractsTotal || a.id.localeCompare(b.id);
      if (state.sort === "actions") return b._actionsCount - a._actionsCount || b._contractsTotal - a._contractsTotal;
      if (state.sort === "conformance") return b._conformanceCount - a._conformanceCount || b._contractsTotal - a._contractsTotal;
      if (state.sort === "name") return loc(a.name, en).localeCompare(loc(b.name, en));
      return (b.featured ? 1 : 0) - (a.featured ? 1 : 0) || b._contractsTotal - a._contractsTotal || a.id.localeCompare(b.id);
    });
    return matched;
  }

  function renderCatalog() {
    const filtered = getFilteredApps();
    const hasFilters = Boolean(state.query || state.category || state.profile !== "all" || state.tags.size > 0);
    if (resetAllBtn) resetAllBtn.hidden = !hasFilters;

    if (countEl) {
      if (filtered.length === catalog.apps.length) {
        countEl.textContent = t(`共 ${filtered.length} 款可信纯 K 应用`, `${filtered.length} verified applications`);
      } else {
        countEl.textContent = t(`筛选出 ${filtered.length} / ${catalog.apps.length} 款应用`, `Showing ${filtered.length} of ${catalog.apps.length} applications`);
      }
    }

    if (emptyEl) emptyEl.hidden = filtered.length > 0;
    const shown = filtered.slice(0, state.limit);

    viewSwitch?.querySelectorAll("button[data-view]").forEach((b) => {
      b.setAttribute("aria-pressed", b.dataset.view === state.view ? "true" : "false");
    });

    if (gridEl && tableWrap) {
      if (state.view === "table" && shown.length > 0) {
        gridEl.hidden = true;
        tableWrap.hidden = false;
        tableWrap.innerHTML = `
          <table class="ks-table">
            <thead>
              <tr>
                <th>${t("应用", "Application")}</th>
                <th>${t("分类", "Category")}</th>
                <th>${t("KAP 动作", "Actions")}</th>
                <th>${t("契约 / 测试", "Proofs / Tests")}</th>
                <th>${t("版本", "Version")}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              ${shown.map((a) => `
                <tr>
                  <td>
                    <a class="ks-table-app" href="${escHtml(`${storePrefix}/apps/${encodeURIComponent(a.id)}/`)}" data-open-app="${escHtml(a.id)}">
                      ${appIconTile(a.icon || a._cat.icon, a._cat.badgeColor, "ks-app-tile--sm")}
                      <span><strong>${escHtml(loc(a.name, en))}</strong><span class="ks-card-id">${escHtml(a.id)} · ${escHtml(loc(a.tagline, en))}</span></span>
                    </a>
                  </td>
                  <td><span class="ks-badge">${escHtml(loc(a._cat.name, en))}</span></td>
                  <td class="ks-mono">${a.actions.map((act) => escHtml(act.id)).join(", ")}</td>
                  <td><span class="ks-badge ks-badge--verified">${a._contractsTotal} · ${a._conformanceCount}</span></td>
                  <td class="ks-mono">v${escHtml(a.version)}</td>
                  <td><button type="button" class="ks-copy-btn" data-open-app="${escHtml(a.id)}">${t("试跑与详情", "Inspect")}</button></td>
                </tr>
              `).join("")}
            </tbody>
          </table>
        `;
      } else {
        tableWrap.hidden = true;
        gridEl.hidden = false;
        gridEl.innerHTML = shown.map((a) => {
          const catName = loc(a._cat.name, en);
          const badges = [
            `<span class="ks-badge ks-badge--verified">k verify · ${a._contractsTotal}</span>`,
            a.featured ? `<span class="ks-badge">${t("精选", "Featured")}</span>` : "",
          ].filter(Boolean).join("");
          return `
            <a class="ks-card" href="${escHtml(`${storePrefix}/apps/${encodeURIComponent(a.id)}/`)}" data-open-app="${escHtml(a.id)}">
              <div class="ks-card-top">
                ${appIconTile(a.icon || a._cat.icon, a._cat.badgeColor)}
                <div class="ks-card-badges">${badges}</div>
              </div>
              <div class="ks-card-body">
                <div class="ks-card-title-row">
                  <strong class="ks-card-name">${escHtml(loc(a.name, en))}</strong>
                  <span class="ks-card-id">${escHtml(a.id)}</span>
                </div>
                <span class="ks-card-sub">${escHtml(catName)} · ${escHtml(a.subsystem || "Kense OS · KAP v1")}</span>
                <p class="ks-card-desc">${escHtml(loc(a.tagline, en) || loc(a.description, en))}</p>
              </div>
              <div class="ks-card-meta">
                <span class="ks-card-meta-left">
                  <span>${a._actionsCount} ${t("动作", "actions")}</span>
                  <span>${a._conformanceCount} ${t("用例", "tests")}</span>
                  <span>${a._offline ? t("离线零权限", "Offline") : escHtml(a.runtime?.network || "sandbox")}</span>
                </span>
                <span class="ks-card-ver">v${escHtml(a.version)}</span>
              </div>
            </a>
          `;
        }).join("");
      }
    }

    if (moreBtn) {
      const rem = filtered.length - shown.length;
      moreBtn.hidden = rem <= 0;
      if (rem > 0) moreBtn.textContent = t(`加载更多（剩余 ${rem} 款）`, `Show more (${rem} remaining)`);
    }

    renderPickedTags();
    syncUrl();
  }

  let suggestIdx = -1;
  function renderSuggestions(val) {
    if (!suggestList || !heroInput) return;
    const q = val.trim().toLowerCase();
    if (!q) {
      suggestList.hidden = true;
      heroInput.setAttribute("aria-expanded", "false");
      suggestIdx = -1;
      return;
    }
    const hits = catalog.apps.filter((a) => a._searchHay.includes(q)).slice(0, 6);
    if (!hits.length) {
      suggestList.hidden = true;
      heroInput.setAttribute("aria-expanded", "false");
      suggestIdx = -1;
      return;
    }
    suggestIdx = -1;
    suggestList.innerHTML = hits.map((a) => `
      <li role="option" aria-selected="false">
        <button type="button" class="ks-suggest-item" data-suggest-app="${escHtml(a.id)}">
          ${appIconTile(a.icon || a._cat.icon, a._cat.badgeColor, "ks-app-tile--sm")}
          <span class="ks-suggest-copy">
            <strong>${escHtml(loc(a.name, en))}</strong>
            <span>${escHtml(loc(a.tagline, en))}</span>
          </span>
          <span class="ks-suggest-cat">${escHtml(loc(a._cat.name, en))}</span>
        </button>
      </li>
    `).join("");
    suggestList.hidden = false;
    heroInput.setAttribute("aria-expanded", "true");
  }

  function openAppDetail(appId, updateHash = true) {
    if (!modal || !modalBody) return;
    const app = catalog.apps.find((a) => a.id === appId);
    if (!app) return;

    const catName = loc(app._cat.name, en);
    if (modalCrumb) {
      modalCrumb.innerHTML = `<span>${t("商店", "Store")}</span><span>/</span><span>${escHtml(catName)}</span><span>/</span><strong>${escHtml(loc(app.name, en))}</strong>`;
    }
    if (modalPermalink) {
      modalPermalink.href = `${storePrefix}/apps/${encodeURIComponent(app.id)}/`;
    }
    mountAppDetail(modalBody, app, catalog, en, storePrefix, (nextId) => openAppDetail(nextId));

    if (!modal.open) modal.showModal();
    if (updateHash) {
      try {
        const url = new URL(location.href);
        url.hash = `app=${encodeURIComponent(app.id)}`;
        history.replaceState(null, "", url.pathname + url.search + url.hash);
      } catch {}
    }
  }

  function closeAppDetail() {
    if (modal?.open) modal.close();
    if (location.hash.startsWith("#app=")) {
      try {
        const url = new URL(location.href);
        url.hash = "";
        history.replaceState(null, "", url.pathname + url.search);
      } catch {}
    }
  }

  function resetAllFilters() {
    state.query = "";
    state.category = "";
    state.profile = "all";
    state.tags.clear();
    state.sort = "suggested";
    state.limit = PAGE_STEP;
    if (filterInput) filterInput.value = "";
    if (heroInput) heroInput.value = "";
    if (sortSelect) sortSelect.value = "suggested";
    profileWrap?.querySelectorAll("button[data-profile]").forEach((b) => {
      b.setAttribute("aria-pressed", b.dataset.profile === "all" ? "true" : "false");
    });
    renderCategoryTiles();
    renderTagOptions(featsFind?.value || "");
    renderCatalog();
  }

  heroInput?.addEventListener("input", () => renderSuggestions(heroInput.value));
  heroInput?.addEventListener("keydown", (e) => {
    if (!suggestList || suggestList.hidden) return;
    const opts = [...suggestList.querySelectorAll("[role='option']")];
    if (!opts.length) return;
    if (e.key === "ArrowDown") {
      e.preventDefault();
      suggestIdx = (suggestIdx + 1) % opts.length;
      opts.forEach((o, i) => o.setAttribute("aria-selected", i === suggestIdx ? "true" : "false"));
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      suggestIdx = (suggestIdx - 1 + opts.length) % opts.length;
      opts.forEach((o, i) => o.setAttribute("aria-selected", i === suggestIdx ? "true" : "false"));
    } else if (e.key === "Enter" && suggestIdx >= 0) {
      e.preventDefault();
      const btn = opts[suggestIdx]?.querySelector("[data-suggest-app]");
      if (btn) { suggestList.hidden = true; openAppDetail(btn.dataset.suggestApp); }
    } else if (e.key === "Escape") {
      suggestList.hidden = true;
      heroInput.setAttribute("aria-expanded", "false");
    }
  });

  heroForm?.addEventListener("submit", (e) => {
    e.preventDefault();
    if (suggestList) suggestList.hidden = true;
    state.query = (heroInput?.value || "").trim();
    state.limit = PAGE_STEP;
    if (filterInput) filterInput.value = state.query;
    renderCatalog();
    document.getElementById("apps")?.scrollIntoView({ behavior: "smooth" });
  });

  filterForm?.addEventListener("submit", (e) => e.preventDefault());
  filterInput?.addEventListener("input", () => {
    state.query = filterInput.value.trim();
    state.limit = PAGE_STEP;
    if (heroInput && document.activeElement !== heroInput) heroInput.value = state.query;
    renderCatalog();
  });

  profileWrap?.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("button[data-profile]");
    if (!btn) return;
    state.profile = btn.dataset.profile || "all";
    state.limit = PAGE_STEP;
    profileWrap.querySelectorAll("button[data-profile]").forEach((b) => b.setAttribute("aria-pressed", b === btn ? "true" : "false"));
    renderCatalog();
  });

  viewSwitch?.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("button[data-view]");
    if (!btn) return;
    state.view = btn.dataset.view === "table" ? "table" : "grid";
    renderCatalog();
  });

  catsWrap?.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("button[data-category]");
    if (!btn) return;
    state.category = btn.dataset.category || "";
    state.limit = PAGE_STEP;
    catsWrap.querySelectorAll("button[data-category]").forEach((b) => b.setAttribute("aria-pressed", b === btn ? "true" : "false"));
    renderCatalog();
  });

  featsBtn?.addEventListener("click", (e) => {
    e.stopPropagation();
    const open = featsPanel?.hidden;
    if (featsPanel) featsPanel.hidden = !open;
    featsBtn.setAttribute("aria-expanded", open ? "true" : "false");
    if (open) featsFind?.focus();
  });

  featsFind?.addEventListener("input", () => renderTagOptions(featsFind.value));
  featsList?.addEventListener("change", (e) => {
    const inp = e.target;
    if (inp?.type !== "checkbox") return;
    if (inp.checked) state.tags.add(inp.value); else state.tags.delete(inp.value);
    state.limit = PAGE_STEP;
    renderTagOptions(featsFind?.value || "");
    renderCatalog();
  });

  pickedWrap?.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("[data-remove-tag]");
    if (!btn) return;
    state.tags.delete(btn.dataset.removeTag);
    state.limit = PAGE_STEP;
    renderTagOptions(featsFind?.value || "");
    renderCatalog();
  });

  sortSelect?.addEventListener("change", () => {
    state.sort = sortSelect.value || "suggested";
    renderCatalog();
  });

  moreBtn?.addEventListener("click", () => {
    state.limit += PAGE_STEP;
    renderCatalog();
  });

  resetAllBtn?.addEventListener("click", resetAllFilters);
  root.querySelector("[data-ks-empty-reset]")?.addEventListener("click", resetAllFilters);

  root.addEventListener("click", (e) => {
    const sug = e.target?.closest?.("[data-suggest-app]");
    if (sug) {
      if (suggestList) suggestList.hidden = true;
      openAppDetail(sug.dataset.suggestApp);
      return;
    }
    const swap = e.target?.closest?.("[data-jump-cat]");
    if (swap) {
      state.category = swap.dataset.jumpCat || "";
      state.limit = PAGE_STEP;
      renderCategoryTiles();
      renderCatalog();
      document.getElementById("apps")?.scrollIntoView({ behavior: "smooth" });
      return;
    }
    const opener = e.target?.closest?.("[data-open-app]");
    if (opener) {
      // Allow Cmd/Ctrl/Middle-click to open standalone `/store/apps/<id>/` in a new tab!
      if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button === 1) return;
      e.preventDefault();
      openAppDetail(opener.dataset.openApp);
    }
  });

  modal?.querySelector("[data-ks-modal-close]")?.addEventListener("click", closeAppDetail);
  modal?.addEventListener("click", (e) => { if (e.target === modal) closeAppDetail(); });
  modal?.addEventListener("cancel", () => {
    if (location.hash.startsWith("#app=")) {
      try {
        const url = new URL(location.href);
        url.hash = "";
        history.replaceState(null, "", url.pathname + url.search);
      } catch {}
    }
  });

  document.addEventListener("click", (e) => {
    if (featsWrap && !featsWrap.contains(e.target) && featsPanel && !featsPanel.hidden) {
      featsPanel.hidden = true;
      featsBtn?.setAttribute("aria-expanded", "false");
    }
    if (heroForm && !heroForm.contains(e.target) && suggestList && !suggestList.hidden) {
      suggestList.hidden = true;
      heroInput?.setAttribute("aria-expanded", "false");
    }
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "/" && !e.metaKey && !e.ctrlKey && !e.altKey) {
      const target = e.target;
      if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA" || target.tagName === "SELECT" || target.isContentEditable)) return;
      e.preventDefault();
      heroInput?.focus();
      heroInput?.select();
    }
  });

  function renderAll() {
    updateStatsAndShelves();
    renderCategoryTiles();
    renderTagOptions(featsFind?.value || "");
    renderCatalog();
    if (location.hash.startsWith("#app=")) {
      const id = decodeURIComponent(location.hash.slice(5));
      if (id) openAppDetail(id, false);
    }
  }

  renderAll();

  const catalogUrl = root.dataset.catalogUrl;
  if (catalogUrl && typeof fetch === "function") {
    fetch(catalogUrl, { cache: "no-cache" })
      .then((res) => (res.ok ? res.json() : null))
      .then((fresh) => {
        if (!fresh || !Array.isArray(fresh.apps)) return;
        const freshKey = fresh.apps.map((a) => `${a.id}@${a.version}`).join(",");
        const currKey = catalog.apps.map((a) => `${a.id}@${a.version}`).join(",");
        if (freshKey !== currKey) {
          catalog = normalizeCatalog(fresh);
          renderAll();
        }
      })
      .catch(() => {});
  }
}
