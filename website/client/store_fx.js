// Interactive client runtime for the Kense App Store (`/store/`, `/en/store/`, and `/store/apps/<id>/`).
// Kense Studio Edition: architectural category glyphs, standardized 64x64 3-layer sculpted
// Kense App Icon emblems (matching `brand_marks.k` + `ICON-01..06`), real-time search & filtering,
// grid/table views, 4-tab live KAP v1 Playground, 30/30 conformance runner, Icon Spec & scaffold builder.

import { simulateKapInvoke, verifyConformanceCase } from "./store_kap.js";

const PAGE_STEP = 24;

// 24x24 architectural monochrome glyphs for category filter capsules & navigation.
const CATEGORY_ICON_PATHS = {
  all: '<rect x="3.5" y="3.5" width="7" height="7" rx="1.8"/><rect x="13.5" y="3.5" width="7" height="7" rx="1.8"/><rect x="3.5" y="13.5" width="7" height="7" rx="1.8"/><rect x="13.5" y="13.5" width="7" height="7" rx="1.8"/>',
  briefcase: '<rect x="3" y="7" width="18" height="13" rx="2.2"/><path d="M8.5 7V5.2A1.7 1.7 0 0 1 10.2 3.5h3.6a1.7 1.7 0 0 1 1.7 1.7V7"/><path d="M3 12.2h18"/>',
  gamepad: '<rect x="2.5" y="6.5" width="19" height="11" rx="4.2"/><path d="M7.5 10v4M5.5 12h4"/><circle cx="15.5" cy="10.8" r="1" fill="currentColor" stroke="none"/><circle cx="17.8" cy="13.2" r="1" fill="currentColor" stroke="none"/>',
  wrench: '<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.1-3.1a5.5 5.5 0 0 1-7.4 7.4l-6.6 6.6a2.1 2.1 0 1 1-3-3l6.6-6.6a5.5 5.5 0 0 1 7.4-7.4Z"/>',
  finance: '<path d="M3.5 17 9 11.5l4 4 7.5-7.5"/><path d="M15.5 8h5v5"/>',
  code: '<path d="m8 8-4 4 4 4M16 8l4 4-4 4M13.5 5.5l-3 13"/>',
  sparkles: '<path d="m12 3 1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9Z"/><path d="M19 15.2l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8Z"/>',
  chart: '<path d="M4 19.5h16"/><rect x="6" y="11" width="3" height="6" rx="1"/><rect x="10.8" y="7" width="3" height="10" rx="1"/><rect x="15.6" y="4" width="3" height="13" rx="1"/>',
  shield: '<path d="M12 3 5 6v6c0 4.5 3 7.8 7 9 4-1.2 7-4.5 7-9V6Z"/><path d="m9.2 12 1.9 1.9 3.8-4"/>',
  media: '<rect x="3" y="5" width="18" height="14" rx="2.6"/><path d="m10 9.2 5.2 2.8-5.2 2.8Z" fill="currentColor" stroke="none"/>',
  education: '<path d="M3.5 6.5 12 3l8.5 3.5L12 10 3.5 6.5Z"/><path d="M6.5 8.5v6c0 1.6 2.5 3 5.5 3s5.5-1.4 5.5-3v-6"/><path d="M20.5 7.5v5.5"/>',
};

// Official Kense App Icon v1 (64x64 viewBox, 6px optical safe zone, 3-layer industrial bevel
// matching Kense homepage `brand_marks.k` emblems — zero generic thin outline squares).
const APP_EMBLEM_PATHS = {
  "file-text": '<rect x="7" y="13" width="50" height="42" rx="10" fill="#1E3A8A"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#2563EB"/><path fill="#60A5FA" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><rect x="17" y="21" width="22" height="4.4" rx="2.2" fill="#EFF6FF"/><rect x="17" y="29" width="30" height="4.2" rx="2.1" fill="#DBEAFE"/><rect x="17" y="37" width="20" height="4.2" rx="2.1" fill="#BFDBFE"/><circle cx="44" cy="39.1" r="3.4" fill="#93C5FD"/>',
  table: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#1D4ED8"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#3B82F6"/><path fill="#93C5FD" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><rect x="15" y="21" width="15" height="9.5" rx="2.8" fill="#EFF6FF"/><rect x="34" y="21" width="15" height="9.5" rx="2.8" fill="#BFDBFE"/><rect x="15" y="34" width="15" height="9.5" rx="2.8" fill="#DBEAFE"/><rect x="34" y="34" width="15" height="9.5" rx="2.8" fill="#60A5FA"/>',
  chess: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#312E81"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#4F46E5"/><path fill="#818CF8" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path fill="#EEF2FF" d="M19 41h26v4H19Zm2-4 3-13 8 6 8-6 3 13Z"/><circle cx="24" cy="21" r="2.6" fill="#C7D2FE"/><circle cx="32" cy="18.5" r="2.8" fill="#EEF2FF"/><circle cx="40" cy="21" r="2.6" fill="#C7D2FE"/>',
  dice: '<rect x="8" y="12" width="48" height="44" rx="12" fill="#4C1D95"/><rect x="8" y="8" width="48" height="44" rx="12" fill="#7C3AED"/><path fill="#A78BFA" d="M20 8h24a12 12 0 0 1 12 12v3H8v-3A12 12 0 0 1 20 8Z"/><circle cx="21" cy="21" r="3.4" fill="#F5F3FF"/><circle cx="43" cy="21" r="3.4" fill="#DDD6FE"/><circle cx="32" cy="30" r="3.6" fill="#FFFFFF"/><circle cx="21" cy="39" r="3.4" fill="#DDD6FE"/><circle cx="43" cy="39" r="3.4" fill="#F5F3FF"/>',
  clock: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#0E7490"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#0891B2"/><path fill="#22D3EE" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><circle cx="32" cy="32.5" r="12.5" stroke="#ECFEFF" stroke-width="3.6" fill="none"/><path d="M32 25.5v7l5.2 3.2" stroke="#FFFFFF" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/><circle cx="32" cy="32.5" r="2.2" fill="#A5F3FC"/>',
  type: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#0369A1"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#0284C7"/><path fill="#38BDF8" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="M19 23.5h26M32 23.5v19" stroke="#FFFFFF" stroke-width="4.6" stroke-linecap="round"/><rect x="23" y="40.5" width="18" height="3.8" rx="1.9" fill="#BAE6FD"/>',
  landmark: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#065F46"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#059669"/><path fill="#34D399" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path fill="#ECFDF5" d="M32 17 16 25h32Z"/><rect x="18.5" y="28" width="4.8" height="12" rx="1.6" fill="#D1FAE5"/><rect x="29.6" y="28" width="4.8" height="12" rx="1.6" fill="#ECFDF5"/><rect x="40.7" y="28" width="4.8" height="12" rx="1.6" fill="#D1FAE5"/><rect x="16" y="41.5" width="32" height="3.6" rx="1.8" fill="#A7F3D0"/>',
  "trending-up": '<rect x="7" y="13" width="50" height="42" rx="10" fill="#047857"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#10B981"/><path fill="#6EE7B7" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="m16 40 9.5-9.5 6.5 6 14-14" stroke="#FFFFFF" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round" fill="none"/><path d="M38 22.5h8v8" stroke="#ECFDF5" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  braces: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#0F172A"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#1E293B"/><path fill="#475569" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="M24 21c-3.2 0-4.5 1.8-4.5 4.8v2.2c0 2-1.4 3.5-3.5 3.5 2.1 0 3.5 1.5 3.5 3.5v2.2c0 3 1.3 4.8 4.5 4.8M40 21c3.2 0 4.5 1.8 4.5 4.8v2.2c0 2 1.4 3.5 3.5 3.5-2.1 0-3.5 1.5-3.5 3.5v2.2c0 3-1.3 4.8-4.5 4.8" stroke="#F8FAFC" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/><path fill="#38BDF8" d="m32 27.5 4 4-4 4-4-4Z"/>',
  "git-branch": '<rect x="7" y="13" width="50" height="42" rx="10" fill="#312E81"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#4338CA"/><path fill="#818CF8" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="M22 23v18M42 23c0 7-4.8 11-20 11" stroke="#E0E7FF" stroke-width="3.8" stroke-linecap="round" fill="none"/><circle cx="22" cy="22" r="4" fill="#FFFFFF"/><circle cx="42" cy="22" r="4" fill="#C7D2FE"/><circle cx="22" cy="41" r="4" fill="#FFFFFF"/>',
  cpu: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#B45309"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#D97706"/><path fill="#FBBF24" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><rect x="22" y="22.5" width="20" height="20" rx="4.5" fill="#FFFBEB"/><rect x="27.5" y="28" width="9" height="9" rx="2" fill="#D97706"/><path d="M27 17.5v4M37 17.5v4M27 43.5v4M37 43.5v4M17 28h4M17 37h4M43 28h4M43 37h4" stroke="#FEF3C7" stroke-width="3.2" stroke-linecap="round"/>',
  sparkles: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#9A3412"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#EA580C"/><path fill="#FB923C" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path fill="#FFF7ED" d="m29 19 3.4 9.2L41.5 31.5 32.4 34.8 29 44l-3.4-9.2-9.1-3.3 9.1-3.3Z"/><path fill="#FDE68A" d="m44.5 21 1.6 4.2 4.2 1.6-4.2 1.6-1.6 4.2-1.6-4.2-4.2-1.6 4.2-1.6Z"/>',
  database: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#115E59"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#0F766E"/><path fill="#2DD4BF" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><ellipse cx="32" cy="23.5" rx="13" ry="4.4" fill="#CCFBF1"/><path d="M19 24v7.5c0 2.4 5.8 4.4 13 4.4s13-2 13-4.4V24" stroke="#99F6E4" stroke-width="3.6" fill="none"/><path d="M19 32v7.5c0 2.4 5.8 4.4 13 4.4s13-2 13-4.4V32" stroke="#5EEAD4" stroke-width="3.6" fill="none"/>',
  "bar-chart": '<rect x="7" y="13" width="50" height="42" rx="10" fill="#0F766E"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#0D9488"/><path fill="#5EEAD4" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><rect x="17" y="33" width="6.5" height="10.5" rx="2.4" fill="#99F6E4"/><rect x="28.8" y="25.5" width="6.5" height="18" rx="2.4" fill="#CCFBF1"/><rect x="40.5" y="19.5" width="6.5" height="24" rx="2.4" fill="#FFFFFF"/>',
  network: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#9F1239"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#E11D48"/><path fill="#FB7185" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="M32 25.5V33M21 38v-5h22v5" stroke="#FFE4E6" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round" fill="none"/><rect x="27" y="18.5" width="10" height="8" rx="2.5" fill="#FFFFFF"/><rect x="16" y="37" width="10" height="8" rx="2.5" fill="#FECDD3"/><rect x="38" y="37" width="10" height="8" rx="2.5" fill="#FECDD3"/>',
  "shield-check": '<path fill="#881337" d="M32 10 53 18.2V34c0 11.4-8.4 20.6-21 24.4C19.4 54.6 11 45.4 11 34V18.2Z"/><path fill="#BE123C" d="M32 7 53 15.2V31c0 11.4-8.4 20.6-21 24.4C19.4 51.6 11 42.4 11 31V15.2Z"/><path fill="#FB7185" d="M32 7 53 15.2v6.2L32 13.6 11 21.4v-6.2Z" opacity="0.65"/><path d="m22.5 31.5 6.4 6.4 13-13.4" stroke="#FFF1F2" stroke-width="4.6" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  // Category fallback emblems
  briefcase: '<rect x="7" y="16" width="50" height="39" rx="10" fill="#1E3A8A"/><rect x="7" y="12" width="50" height="39" rx="10" fill="#2563EB"/><path d="M23 12V9.5a3 3 0 0 1 3-3h12a3 3 0 0 1 3 3V12" stroke="#93C5FD" stroke-width="4" fill="none"/><rect x="7" y="27" width="50" height="4.5" fill="#1D4ED8"/><rect x="27" y="25" width="10" height="8.5" rx="2.5" fill="#EFF6FF"/>',
  gamepad: '<path fill="#312E81" d="M18 18h28c7.2 0 12 5.4 12 12.6v9.4c0 5.4-4 9.6-9.2 9.6-3.1 0-5.8-1.5-7.6-4l-2.6-3.6H25.4l-2.6 3.6c-1.8 2.5-4.5 4-7.6 4C10 49.6 6 45.4 6 40v-9.4C6 23.4 10.8 18 18 18Z"/><path fill="#4F46E5" d="M18 14h28c7.2 0 12 5.2 12 12.2v8.8c0 5.2-4 9.2-9.2 9.2-3.1 0-5.8-1.4-7.6-3.8l-2.6-3.4H25.4l-2.6 3.4c-1.8 2.4-4.5 3.8-7.6 3.8C10 44.2 6 40.2 6 35v-8.8C6 19.2 10.8 14 18 14Z"/><path fill="#EEF2FF" d="M19.5 22h4v4.5H28v4h-4.5V35h-4v-4.5H15v-4h4.5V22Z"/><circle cx="44.5" cy="26" r="2.8" fill="#EEF2FF"/><circle cx="38.5" cy="31.5" r="2.8" fill="#C7D2FE"/>',
  wrench: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#0E7490"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#0891B2"/><path fill="#22D3EE" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="M36 22a7.2 7.2 0 0 0-8.4 9.6l-7.2 7.2a2.8 2.8 0 0 0 4 4l7.2-7.2A7.2 7.2 0 0 0 41.2 27l-4.2 4.2-4-4Z" fill="#ECFEFF"/>',
  finance: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#065F46"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#059669"/><path fill="#34D399" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="m17 39 9-9 6 6 13-13" stroke="#ECFDF5" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round" fill="none"/><path d="M37 23h8v8" stroke="#A7F3D0" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  code: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#1E293B"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#334155"/><path fill="#64748B" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path d="m24 25-7.5 7 7.5 7M40 25l7.5 7-7.5 7M34.5 22l-5 20" stroke="#F8FAFC" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  chart: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#0F766E"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#14B8A6"/><path fill="#5EEAD4" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><rect x="17" y="33" width="6.5" height="10.5" rx="2.4" fill="#CCFBF1"/><rect x="28.8" y="25.5" width="6.5" height="18" rx="2.4" fill="#FFFFFF"/><rect x="40.5" y="20" width="6.5" height="23.5" rx="2.4" fill="#99F6E4"/>',
  shield: '<path fill="#881337" d="M32 10 53 18.2V34c0 11.4-8.4 20.6-21 24.4C19.4 54.6 11 45.4 11 34V18.2Z"/><path fill="#E11D48" d="M32 7 53 15.2V31c0 11.4-8.4 20.6-21 24.4C19.4 51.6 11 42.4 11 31V15.2Z"/><path d="m22.5 31.5 6.4 6.4 13-13.4" stroke="#FFF1F2" stroke-width="4.6" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
  media: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#9A3412"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#EA580C"/><path fill="#FB923C" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path fill="#FFF7ED" d="m25 22 17 10-17 10Z"/>',
  education: '<rect x="7" y="13" width="50" height="42" rx="10" fill="#1E40AF"/><rect x="7" y="9" width="50" height="42" rx="10" fill="#2563EB"/><path fill="#60A5FA" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/><path fill="#EFF6FF" d="M32 20 16 26.8 32 33.6 48 26.8Z"/><path d="M21 30.5v7.5c0 2.5 4.9 4.5 11 4.5s11-2 11-4.5v-7.5" stroke="#DBEAFE" stroke-width="3.6" stroke-linecap="round" fill="none"/>',
};

const ICON_SPEC_RULES = [
  { id: "ICON-01", zh: "文件与体积", en: "Path & Budget", descZh: "自定义图标放置于 package/assets/icon.svg，纯 UTF-8 矢量 SVG，体积 ≤ 16 KiB（16,384 B）。", descEn: "Place custom SVG at package/assets/icon.svg, UTF-8 vector only, <= 16 KiB (16,384 bytes)." },
  { id: "ICON-02", zh: "画布与安全区", en: "Canvas & Safe Zone", descZh: "固定 viewBox=\"0 0 64 64\" 与 fill=\"none\"；主轮廓置于 6..58（52×52 安全区），建议圆角 rx=\"10..14\"。", descEn: 'Declare viewBox="0 0 64 64" and fill="none"; keep live artwork within 6..58 (52x52 safe zone), rx="10..14".' },
  { id: "ICON-03", zh: "3 层工业立体语法", en: "3-Layer Kense Grammar", descZh: "与主站徽标一致：4px 深色立体底座 + 主饱和面 + 顶部高光倒角 + 清晰前景符号（笔画 ≥ 2.5px），禁止内嵌小字。", descEn: "Match Kense core emblems: 4px lower bevel base + anodized face + top chamfer highlight + crisp symbol (stroke >= 2.5px, no text)." },
  { id: "ICON-04", zh: "亮/暗双面对比度", en: "Light & Dark Parity", descZh: "须同时在浅瓷（#f6f6f5）与深曜石（#15171b）底座上保持 ≥ 3:1 外缘对比度，避免无边界纯白/纯黑剪影。", descEn: "Maintain >= 3:1 outer contrast on both light porcelain (#f6f6f5) and dark obsidian (#15171b) plinths." },
  { id: "ICON-05", zh: "零不安全构造", en: "Fail-Closed Safety", descZh: "严禁 <script>、on* 事件属性、<foreignObject>、<style>、外链 http(s):// 及 javascript:，CI 门禁自动拦截。", descEn: "Forbids <script>, on* handlers, <foreignObject>, <style>, external URLs, and javascript:; rejected fail-closed by CI." },
  { id: "ICON-06", zh: "声明与回退", en: "Manifest Binding", descZh: "store.json 中 \"icon\" 填 \"package/assets/icon.svg\" 或标准内置键名；由 build-catalog.mjs --check 校验。", descEn: 'Set store.json "icon" to "package/assets/icon.svg" or a canonical KStore key validated by build-catalog.mjs --check.' },
];

const STARTER_ICON_SVG = `<svg viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg">
  <!-- 1. 4px lower bevel extrusion (safe zone 6..58) -->
  <rect x="7" y="13" width="50" height="42" rx="10" fill="#1E3A8A"/>
  <!-- 2. Primary anodized face -->
  <rect x="7" y="9" width="50" height="42" rx="10" fill="#2563EB"/>
  <!-- 3. Top specular chamfer highlight -->
  <path fill="#60A5FA" d="M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z"/>
  <!-- 4. High-contrast geometric foreground glyph -->
  <path d="m22 28 8 6-8 6m11 0h10" stroke="#EFF6FF" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/>
</svg>`;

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

function categoryIconSvg(iconKey, size = 15) {
  const path = CATEGORY_ICON_PATHS[iconKey] || CATEGORY_ICON_PATHS.all;
  return `<svg class="ks-cat-ico" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${path}</svg>`;
}

function isSafeCustomIconSvg(svg) {
  if (typeof svg !== "string" || svg.length === 0 || svg.length > 16384) return false;
  const s = svg.trim();
  if (!/^<svg\b/i.test(s) || !/<\/svg>\s*$/i.test(s)) return false;
  if (!/\bviewBox\s*=\s*["']0\s+0\s+64\s+64["']/.test(s)) return false;
  if (/<(?:script|foreignObject|iframe|object|embed|style|animate|animateTransform|set)\b|\bon[a-z]+\s*=|javascript:|https?:\/\/|@import/i.test(s)) return false;
  return true;
}

// Official Kense App Icon v1 renderer (64x64 sculpted emblem matching homepage `brand_marks.k`)
function appIconTile(icon, sizeClass = "", customSvg = "") {
  const px = sizeClass === "ks-app-tile--lg" ? 52 : sizeClass === "ks-app-tile--sm" ? 28 : 40;
  const cls = sizeClass ? `ks-app-tile ${sizeClass}` : "ks-app-tile";
  if (customSvg && isSafeCustomIconSvg(customSvg)) {
    const sized = customSvg.trim().replace(/^<svg\b/i, `<svg class="kense-emblem-svg" width="${px}" height="${px}" aria-hidden="true"`);
    return `<span class="${cls}" aria-hidden="true">${sized}</span>`;
  }
  const paths = APP_EMBLEM_PATHS[icon] || APP_EMBLEM_PATHS.code;
  return `<span class="${cls}" aria-hidden="true"><svg class="kense-emblem-svg" width="${px}" height="${px}" viewBox="0 0 64 64" fill="none" aria-hidden="true">${paths}</svg></span>`;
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
    if (line.startsWith("### ")) blocks.push(`<h5 class="ks-doc-h">${fmtInline(line.slice(4))}</h5>`);
    else if (line.startsWith("## ")) blocks.push(`<h4 class="ks-doc-h">${fmtInline(line.slice(3))}</h4>`);
    else if (line.startsWith("# ")) blocks.push(`<h4 class="ks-doc-h">${fmtInline(line.slice(2))}</h4>`);
    else if (line.startsWith("- ")) blocks.push(`<p class="ks-detail-docs">• ${fmtInline(line.slice(2))}</p>`);
    else blocks.push(`<p class="ks-detail-docs">${fmtInline(line)}</p>`);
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
      _cat: cat || { id: a.category, icon: a.icon || "code", name: { zh: a.category, en: a.category } },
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

function renderAppCardHtml(a, en, storePrefix, withModalHook = true) {
  const t = (zh, eng) => (en ? eng : zh);
  const catName = loc(a._cat.name, en);
  const openAttr = withModalHook ? ` data-open-app="${escHtml(a.id)}"` : "";
  return `
    <a class="ks-card" href="${escHtml(`${storePrefix}/apps/${encodeURIComponent(a.id)}/`)}"${openAttr}>
      <div class="ks-card-top">
        ${appIconTile(a.icon || a._cat.icon, "", a.iconSvg)}
        <div class="ks-card-right">
          ${a.featured ? `<span class="ks-card-featured">${t("精选", "Featured")}</span>` : ""}
          <span class="ks-verified-mark"><span class="ks-verified-dot" aria-hidden="true"></span>${a._contractsTotal} ${t("契约", "proofs")}</span>
        </div>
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
          <span>·</span>
          <span>${a._conformanceCount} ${t("用例", "tests")}</span>
          <span>·</span>
          <span>${a._offline ? t("离线", "Offline") : escHtml(a.runtime?.network || "sandbox")}</span>
        </span>
        <span class="ks-card-ver">v${escHtml(a.version)} <span class="ks-card-go" aria-hidden="true">↗</span></span>
      </div>
    </a>
  `;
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
    : t("零权限 · 完全离线", "Zero permissions · Offline");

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
            ${act.idempotency ? `<span class="ks-badge ks-badge--ok">${escHtml(act.idempotency)}</span>` : ""}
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
        ${(f.tests || []).map((tid) => `<span class="ks-badge ks-badge--ok">${escHtml(tid)}</span>`).join("")}
      </div>
    </div>
  `).join("");

  const step1Cmd = `${cmds.clone}\n${cmds.verify}`;
  const step2Cmd = `${cmds.approval}\n${cmds.install}\n${cmds.invoke}`;

  container.innerHTML = `
    <div class="ks-detail-head">
      ${appIconTile(app.icon || app._cat.icon, "ks-app-tile--lg", app.iconSvg)}
      <div class="ks-detail-head-copy">
        <h2 id="ks-modal-title">${escHtml(loc(app.name, en))} <span class="ks-verified-mark"><span class="ks-verified-dot" aria-hidden="true"></span>k verify · KAP v1</span></h2>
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

      <div class="ks-install-stack">
        <div class="ks-detail-box">
          <div class="ks-detail-tabs">
            <span class="ks-box-label">${t("1. 拉取 KStore 并运行原生形式化验证", "1. Clone KStore & Run Formal Verification")}</span>
            <button type="button" class="ks-copy-btn" data-copy="${escHtml(step1Cmd)}" data-kind="command">${copyMarkSvg()}<span>${t("复制", "Copy")}</span></button>
          </div>
          <pre class="ks-code-block ks-code-block--wrap">${escHtml(step1Cmd)}</pre>
        </div>

        <div class="ks-detail-box">
          <div class="ks-detail-tabs">
            <span class="ks-box-label">${t("2. 桌面审批（KAP-07）、显式安装与语义调用", "2. Desktop Approval (KAP-07), Install & Invoke")}</span>
            <button type="button" class="ks-copy-btn" data-copy="${escHtml(step2Cmd)}" data-kind="command">${copyMarkSvg()}<span>${t("复制", "Copy")}</span></button>
          </div>
          <pre class="ks-code-block ks-code-block--wrap">${escHtml(step2Cmd)}</pre>
        </div>
      </div>

      <div class="ks-detail-chips">
        <span class="ks-badge">${escHtml(app.subsystem || "Kense OS Subsystem")}</span>
        ${(app.tags || []).map((tg) => `<span class="ks-badge">#${escHtml(tg)}</span>`).join("")}
      </div>

      <div class="ks-detail-links">
        <button type="button" class="kense-pill kense-pill--solid" data-jump-playground>${t("在线试跑 KAP v1 动作 →", "Try in Live Playground →")}</button>
        <a class="kense-pill kense-pill--outline" href="${escHtml(`${repo}/tree/main/${app.path}`)}" target="_blank" rel="noreferrer">${t("查看 KStore 源码 ↗", "View Source on GitHub ↗")}</a>
        <a class="kense-pill kense-pill--outline" href="${escHtml(`${repo}/blob/main/${app.sourcePath}`)}" target="_blank" rel="noreferrer">src/main.k ↗</a>
      </div>
    </div>

    <div class="ks-dtab-pane" data-dtab-pane="playground" hidden>
      <div class="ks-playground" data-ks-playground>
        <div class="ks-pg-bar">
          <div class="ks-sub-tabs" data-pg-actions>
            ${app.actions.map((a, idx) => `<button type="button" class="ks-sub-tab" aria-selected="${idx === 0 ? "true" : "false"}" data-pg-action="${escHtml(a.id)}">${escHtml(a.id)}</button>`).join("")}
          </div>
          <span class="ks-verified-mark"><span class="ks-verified-dot" aria-hidden="true"></span>kense-os.kap.v1 · offline</span>
        </div>
        <p class="ks-pg-desc" data-pg-desc>${fmtInline(firstAct?.description || "")}</p>
        <div class="ks-pg-grid">
          <div class="ks-pg-pane">
            <div class="ks-pg-pane-head">
              <label class="ks-box-label" for="ks-pg-input-${escHtml(app.id)}">${t("输入载荷 (JSON)", "Input Payload (JSON)")}</label>
              <button type="button" class="ks-copy-btn ks-run-btn" data-pg-run>▶ ${t("执行 kap.invoke", "Run kap.invoke")}</button>
            </div>
            <textarea id="ks-pg-input-${escHtml(app.id)}" class="ks-pg-textarea" rows="7" spellcheck="false" data-pg-input>${escHtml(JSON.stringify(actionSampleInput(firstAct), null, 2))}</textarea>
            <p class="ks-pg-err" data-pg-err hidden></p>
          </div>
          <div class="ks-pg-pane">
            <div class="ks-pg-pane-head">
              <span class="ks-box-label">${t("KAP v1 响应帧", "KAP v1 Response Frame")}</span>
              <span class="ks-badge ks-badge--ok" data-pg-status>ok: true</span>
            </div>
            <pre class="ks-code-block ks-pg-output" data-pg-output></pre>
          </div>
        </div>
        <div class="ks-detail-box">
          <div class="ks-detail-tabs">
            <span class="ks-box-label">${t("等效 Kense OS CLI 命令", "Equivalent Kense OS CLI")}</span>
            <button type="button" class="ks-copy-btn" data-pg-cli-copy data-copy="" data-kind="command">${copyMarkSvg()}<span>${t("复制", "Copy")}</span></button>
          </div>
          <pre class="ks-code-block ks-code-block--wrap" data-pg-cli></pre>
        </div>
      </div>

      <div class="ks-detail-section">
        <h3>${t("已声明能力与封闭 JSON Schema 2020-12", "Declared Capabilities & Closed JSON Schemas")}</h3>
        <div class="ks-action-list">${schemasHtml}</div>
      </div>
    </div>

    <div class="ks-dtab-pane" data-dtab-pane="conformance" hidden>
      <div class="ks-conf-bar">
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
      <div class="ks-wb-bar">
        <div class="ks-sub-tabs" role="tablist">
          ${app.docs?.user ? `<button type="button" class="ks-sub-tab" role="tab" aria-selected="true" data-doc-tab="user">${t("人类指南 (user.md)", "User Guide (user.md)")}</button>` : ""}
          ${app.docs?.agent ? `<button type="button" class="ks-sub-tab" role="tab" aria-selected="${app.docs?.user ? "false" : "true"}" data-doc-tab="agent">${t("智能体协议 (agent.md)", "Agent Guide (agent.md)")}</button>` : ""}
        </div>
      </div>
      <div class="ks-doc-card" data-ks-doc-pane>${formatSimpleDoc(app.docs?.user || app.docs?.agent || "")}</div>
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
      pgStatus.className = sim.ok ? "ks-badge ks-badge--ok" : "ks-badge ks-badge--err";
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

  const runConfBtn = container.querySelector("[data-run-conformance]");
  runConfBtn?.addEventListener("click", () => {
    let passed = 0;
    app.conformance.forEach((tc, i) => {
      const res = verifyConformanceCase(tc);
      if (res.passed) passed += 1;
      const badge = container.querySelector(`[data-conf-status="${i}"]`);
      if (badge) {
        badge.textContent = res.passed ? "PASS" : "FAIL";
        badge.className = res.passed ? "ks-badge ks-badge--ok" : "ks-badge ks-badge--err";
      }
    });
    runConfBtn.textContent = `✓ ${passed}/${app.conformance.length} PASS`;
  });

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

function mountIconSpecPanel(host, en) {
  if (!host) return;
  const t = (zh, eng) => (en ? eng : zh);
  const sampleKeys = ["file-text", "landmark", "sparkles", "braces", "database", "shield-check", "clock", "chess"];
  let selectedKey = "file-text";

  function renderBlueprint(key) {
    const paths = APP_EMBLEM_PATHS[key] || APP_EMBLEM_PATHS["file-text"];
    return `
      <svg class="ks-icon-blueprint-svg" viewBox="0 0 64 64" fill="none" aria-hidden="true">
        <rect x="0.5" y="0.5" width="63" height="63" stroke="currentColor" stroke-opacity="0.14" stroke-width="0.6"/>
        <rect x="6" y="6" width="52" height="52" rx="10" stroke="currentColor" stroke-opacity="0.28" stroke-width="0.65" stroke-dasharray="2 2"/>
        <line x1="32" y1="0" x2="32" y2="64" stroke="currentColor" stroke-opacity="0.12" stroke-width="0.5"/>
        <line x1="0" y1="32" x2="64" y2="32" stroke="currentColor" stroke-opacity="0.12" stroke-width="0.5"/>
        <g>${paths}</g>
      </svg>
    `;
  }

  function renderPreview() {
    const bpEl = host.querySelector("[data-icon-bp]");
    const lightEl = host.querySelector("[data-icon-swatch-light]");
    const darkEl = host.querySelector("[data-icon-swatch-dark]");
    if (bpEl) bpEl.innerHTML = renderBlueprint(selectedKey);
    const makeSizes = () => [52, 40, 24].map((sz) => `
      <span class="ks-swatch-item">
        <svg class="kense-emblem-svg" width="${sz}" height="${sz}" viewBox="0 0 64 64" fill="none" aria-hidden="true">${APP_EMBLEM_PATHS[selectedKey] || APP_EMBLEM_PATHS.code}</svg>
        <small>${sz}px</small>
      </span>
    `).join("");
    if (lightEl) lightEl.innerHTML = makeSizes();
    if (darkEl) darkEl.innerHTML = makeSizes();
    host.querySelectorAll("[data-icon-pick]").forEach((b) => {
      b.setAttribute("aria-pressed", b.dataset.iconPick === selectedKey ? "true" : "false");
    });
  }

  host.innerHTML = `
    <div class="ks-icon-spec-grid">
      <div class="ks-icon-spec-visual">
        <div class="ks-icon-bp-card">
          <div class="ks-icon-bp-head">
            <span class="ks-box-label">Kense App Icon v1 · 64×64 Keyline</span>
            <span class="ks-card-id">safe zone 6..58 (52×52)</span>
          </div>
          <div class="ks-icon-bp-stage" data-icon-bp></div>
          <div class="ks-icon-picker" role="group" aria-label="${t("预览标准图标样例", "Preview standard emblems")}">
            ${sampleKeys.map((k) => `<button type="button" class="ks-icon-pick-btn" data-icon-pick="${k}" aria-pressed="${k === selectedKey ? "true" : "false"}" title="${k}"><svg width="24" height="24" viewBox="0 0 64 64" fill="none" aria-hidden="true">${APP_EMBLEM_PATHS[k]}</svg></button>`).join("")}
          </div>
        </div>
        <div class="ks-icon-swatches">
          <div class="ks-swatch ks-swatch--light">
            <span class="ks-swatch-label">${t("浅瓷底座 #f6f6f5", "Light Plinth #f6f6f5")}</span>
            <div class="ks-swatch-row" data-icon-swatch-light></div>
          </div>
          <div class="ks-swatch ks-swatch--dark">
            <span class="ks-swatch-label">${t("深曜石 #15171b", "Dark Plinth #15171b")}</span>
            <div class="ks-swatch-row" data-icon-swatch-dark></div>
          </div>
        </div>
      </div>

      <div class="ks-icon-spec-rules">
        <div class="ks-table-wrap ks-table-wrap--flush">
          <table class="ks-table">
            <thead><tr><th>${t("规则", "Rule")}</th><th>${t("规范项", "Requirement")}</th><th>${t("准入与设计标准", "Admission & Visual Standard")}</th></tr></thead>
            <tbody>
              ${ICON_SPEC_RULES.map((r) => `
                <tr>
                  <td class="ks-mono ks-rule-id"><strong>${r.id}</strong></td>
                  <td><span class="ks-badge">${escHtml(t(r.zh, r.en))}</span></td>
                  <td>${escHtml(t(r.descZh, r.descEn))}</td>
                </tr>
              `).join("")}
            </tbody>
          </table>
        </div>
        <div class="ks-detail-box" style="margin-top:14px">
          <div class="ks-detail-tabs">
            <span class="ks-box-label">${t("标准 package/assets/icon.svg 模板", "Starter package/assets/icon.svg Template")}</span>
            <button type="button" class="ks-copy-btn" data-copy="${escHtml(STARTER_ICON_SVG)}" data-kind="text" data-spring-copy>${copyMarkSvg()}<span>${t("复制 SVG", "Copy SVG")}</span></button>
          </div>
          <pre class="ks-code-block ks-code-block--wrap">${escHtml(STARTER_ICON_SVG)}</pre>
        </div>
      </div>
    </div>
  `;

  host.addEventListener("click", (e) => {
    const btn = e.target?.closest?.("[data-icon-pick]");
    if (!btn) return;
    selectedKey = btn.dataset.iconPick;
    renderPreview();
  });
  renderPreview();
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
        relGrid.innerHTML = peers.map((p) => renderAppCardHtml(p, en, storePrefix, false)).join("");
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

  // CLI & Agent Presets inside Workbench Tab 1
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

  // Icon Specification Workbench Tab 3 (`ICON-01..06` + live 64x64 blueprint)
  mountIconSpecPanel(root.querySelector("[data-ks-icon-spec]"), en);

  // KAP-01 .. KAP-10 Rules Table inside Workbench Tab 4
  const rulesWrap = root.querySelector("[data-ks-rules-table]");
  if (rulesWrap) {
    rulesWrap.innerHTML = `
      <table class="ks-table">
        <thead><tr><th>${t("规则", "Rule")}</th><th>${t("原则", "Requirement")}</th><th>${t("Kense OS 子系统执行方式", "Enforcement in Kense OS Subsystem")}</th></tr></thead>
        <tbody>
          ${KAP_RULES.map((r) => `
            <tr>
              <td class="ks-mono ks-rule-id"><strong>${r.id}</strong></td>
              <td><span class="ks-badge">${escHtml(t(r.zh, r.en))}</span></td>
              <td>${escHtml(t(r.descZh, r.descEn))}</td>
            </tr>
          `).join("")}
        </tbody>
      </table>
    `;
  }

  // Interactive Submit Scaffold Builder inside Workbench Tab 2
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
      submitStatusEl.className = valid ? "ks-path-tag" : "ks-path-tag ks-path-tag--err";
    }
    const cmd = `git clone git@github.com:kense-labs/kstore.git\ncd kstore\nmkdir -p apps/${cat.id}/${safeId}/{src,package/assets,package/schemas,package/tests,package/docs}\n\n# Add 64x64 SVG icon (package/assets/icon.svg, ICON-01..06), then verify:\nmake check`;
    const meta = JSON.stringify({
      schema: "kense-store.app-meta.v1",
      id: safeId,
      category: cat.id,
      featured: false,
      icon: "package/assets/icon.svg",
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

  function updateStatsAndHeroPicks() {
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

    if (picksEl) {
      const picks = [...catalog.apps]
        .sort((a, b) => (b.featured ? 1 : 0) - (a.featured ? 1 : 0) || b._contractsTotal - a._contractsTotal)
        .slice(0, 3);
      picksEl.innerHTML = picks.map((a) => `
        <button type="button" class="ks-pick-pill" data-open-app="${escHtml(a.id)}">
          <span>${escHtml(loc(a.name, en))}</span>
          <span class="ks-pick-arrow" aria-hidden="true">↗</span>
        </button>
      `).join("");
    }

    if (submitCatsEl) {
      submitCatsEl.innerHTML = catalog.categories.map((cat) => `
        <button type="button" class="ks-sub-tab ks-sub-tab--ico" aria-selected="${state.submitCat === cat.id ? "true" : "false"}" data-submit-cat="${escHtml(cat.id)}">${categoryIconSvg(cat.icon, 14)}<span>${escHtml(loc(cat.name, en))}</span></button>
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

  function renderCategoryPills() {
    if (!catsWrap) return;
    const total = catalog.apps.length;
    const allBtn = `
      <button type="button" class="ks-cat-pill" data-category="" aria-pressed="${state.category === "" ? "true" : "false"}">
        ${categoryIconSvg("all", 15)}
        <span>${t("全部", "All")}</span>
        <span class="ks-cat-n">${total}</span>
      </button>
    `;
    const pills = catalog.categories.map((cat) => {
      const n = catalog.apps.filter((a) => a.category === cat.id).length;
      const pressed = state.category === cat.id ? "true" : "false";
      return `
        <button type="button" class="ks-cat-pill" data-category="${escHtml(cat.id)}" aria-pressed="${pressed}">
          ${categoryIconSvg(cat.icon || cat.id, 15)}
          <span>${escHtml(loc(cat.name, en))}</span>
          <span class="ks-cat-n">${n}</span>
        </button>
      `;
    }).join("");
    catsWrap.innerHTML = allBtn + pills;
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
                <th>${t("契约 / 用例", "Proofs / Tests")}</th>
                <th>${t("版本", "Version")}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              ${shown.map((a) => `
                <tr>
                  <td>
                    <a class="ks-table-app" href="${escHtml(`${storePrefix}/apps/${encodeURIComponent(a.id)}/`)}" data-open-app="${escHtml(a.id)}">
                      ${appIconTile(a.icon || a._cat.icon, "ks-app-tile--sm", a.iconSvg)}
                      <span><strong>${escHtml(loc(a.name, en))}</strong><span class="ks-card-id">${escHtml(a.id)} · ${escHtml(loc(a.tagline, en))}</span></span>
                    </a>
                  </td>
                  <td><span class="ks-badge">${categoryIconSvg(a._cat.icon || a.category, 13)} ${escHtml(loc(a._cat.name, en))}</span></td>
                  <td class="ks-mono">${a.actions.map((act) => escHtml(act.id)).join(", ")}</td>
                  <td><span class="ks-verified-mark"><span class="ks-verified-dot" aria-hidden="true"></span>${a._contractsTotal} · ${a._conformanceCount}</span></td>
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
        gridEl.innerHTML = shown.map((a) => renderAppCardHtml(a, en, storePrefix, true)).join("");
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
          ${appIconTile(a.icon || a._cat.icon, "ks-app-tile--sm", a.iconSvg)}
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
    renderCategoryPills();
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
  root.querySelector("[data-ks-jump-submit]")?.addEventListener("click", (e) => {
    e.preventDefault();
    root.querySelector('[data-kense-tab="submit"]')?.click();
    document.getElementById("cli")?.scrollIntoView({ behavior: "smooth" });
  });

  root.addEventListener("click", (e) => {
    const sug = e.target?.closest?.("[data-suggest-app]");
    if (sug) {
      if (suggestList) suggestList.hidden = true;
      openAppDetail(sug.dataset.suggestApp);
      return;
    }
    const opener = e.target?.closest?.("[data-open-app]");
    if (opener) {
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
    updateStatsAndHeroPicks();
    renderCategoryPills();
    renderTagOptions(featsFind?.value || "");
    renderCatalog();
    if (location.hash.startsWith("#app=")) {
      const id = decodeURIComponent(location.hash.slice(5));
      if (id) openAppDetail(id, false);
    } else if (location.hash === "#submit") {
      root.querySelector('[data-kense-tab="submit"]')?.click();
    } else if (location.hash === "#icon-spec") {
      root.querySelector('[data-kense-tab="icons"]')?.click();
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
