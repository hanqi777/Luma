const concepts = {
  monolith: {
    layout: "dock",
    label: "MONOLITH PRO",
    filter: "鲜映",
    ratio: "4:3"
  },
  aerial: {
    layout: "rails",
    label: "AERIAL CONSOLE",
    filter: "城市胶片",
    ratio: "16:9"
  },
  optical: {
    layout: "lab",
    label: "OPTICAL LAB",
    filter: "人像",
    ratio: "1:1"
  },
  tactical: {
    layout: "grid",
    label: "TACTICAL MINIMAL",
    filter: "夜景",
    ratio: "4:3"
  },
  neo: {
    layout: "stack",
    label: "NEO EMBOSS",
    filter: "蓝调时刻",
    ratio: "4:3"
  },
  lucid: {
    layout: "lucid",
    label: "LUCID SLATE",
    filter: "奶油晨光",
    ratio: "4:3"
  },
  orbit: {
    layout: "orbit",
    label: "ORBIT LENS",
    filter: "复古绿",
    ratio: "1:1"
  },
  ribbon: {
    layout: "ribbon",
    label: "FILTER RIBBON",
    filter: "漏光",
    ratio: "16:9"
  },
  split: {
    layout: "split",
    label: "SPLIT DECK",
    filter: "暗房黑白",
    ratio: "4:3"
  },
  prism: {
    layout: "prism",
    label: "PRISM FLOW",
    filter: "柔焦",
    ratio: "4:3"
  },
  cinema: {
    layout: "cinema",
    label: "CINEMA BODY",
    filter: "城市胶片",
    ratio: "16:9"
  },
  wafer: {
    layout: "wafer",
    label: "WAFER CONTROL",
    filter: "鲜映",
    ratio: "1:1"
  },
  vault: {
    layout: "vault",
    label: "VAULT GLASS",
    filter: "夜景",
    ratio: "4:3"
  },
  pulse: {
    layout: "pulse",
    label: "PULSE BAR",
    filter: "蓝调时刻",
    ratio: "4:3"
  },
  field: {
    layout: "field",
    label: "FIELD KIT",
    filter: "人像",
    ratio: "4:3"
  },
  arctic: {
    layout: "arctic",
    label: "ARCTIC GLASS",
    filter: "蓝调时刻",
    ratio: "4:3"
  },
  tide: {
    layout: "tide",
    label: "DEEP TIDE",
    filter: "夜景",
    ratio: "16:9"
  },
  frost: {
    layout: "frost",
    label: "FROSTED PANEL",
    filter: "柔焦",
    ratio: "4:3"
  },
  aurora: {
    layout: "aurora",
    label: "AURORA ARC",
    filter: "复古绿",
    ratio: "1:1"
  },
  mineral: {
    layout: "mineral",
    label: "MINERAL BLUE",
    filter: "城市胶片",
    ratio: "4:3"
  },
  polar: {
    layout: "polar",
    label: "POLAR WHITE",
    filter: "奶油晨光",
    ratio: "4:3"
  },
  cobalt: {
    layout: "cobalt",
    label: "COBALT STUDIO",
    filter: "鲜映",
    ratio: "16:9"
  },
  mist: {
    layout: "mist",
    label: "MIST FRAME",
    filter: "人像",
    ratio: "4:3"
  },
  sonic: {
    layout: "sonic",
    label: "SONIC BLUE",
    filter: "漏光",
    ratio: "4:3"
  },
  lunar: {
    layout: "lunar",
    label: "LUNAR SILVER",
    filter: "暗房黑白",
    ratio: "1:1"
  }
};

function ticks() {
  return Array.from({ length: 31 }, (_, index) => {
    const value = index - 10;
    const classes = ["tick"];
    if (value % 5 === 0) classes.push("major");
    if (value >= 0 && value <= 5) classes.push("active");
    return `<span class="${classes.join(" ")}"></span>`;
  }).join("");
}

function filterDots() {
  return Array.from({ length: 10 }, (_, index) => (
    `<span class="filter-dot${index === 2 ? " active" : ""}"></span>`
  )).join("");
}

function ratioButtons(active = "4:3") {
  return ["16:9", "4:3", "1:1"].map((ratio) => (
    `<button class="ratio${ratio === active ? " active" : ""}">${ratio}</button>`
  )).join("");
}

function topBar() {
  return `
    <div class="status-bar">
      <span>9:41</span>
      <div class="status-icons">
        <span class="signal"></span>
        <span class="battery"></span>
      </div>
    </div>
  `;
}

function preview(filter) {
  return `
    <section class="preview-card" aria-label="live camera preview">
      <div class="preview-glass">
        <div class="filter-title">${filter}</div>
      </div>
    </section>
  `;
}

function flashButton(extra = "") {
  return `<button class="flash ${extra}" aria-label="flash off">⌁</button>`;
}

function shutterSet() {
  return `
    <button class="icon-btn album" aria-label="album">▧</button>
    <button class="shutter" aria-label="save photo"></button>
    <button class="icon-btn flip" aria-label="flip camera">↻</button>
  `;
}

function strengthBlock() {
  return `
    <section class="strength" aria-label="filter intensity">
      <div class="intensity">+0.5</div>
      <div class="slider">${ticks()}</div>
    </section>
  `;
}

function renderDock(concept) {
  return `
    ${topBar()}
    <div class="mark">LUMA</div>
    <main class="dock-stage">
      ${preview(concept.filter)}
      ${flashButton()}
    </main>
    ${strengthBlock()}
    <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
    <section class="filter-strip">${filterDots()}</section>
    <section class="command-dock">${shutterSet()}</section>
  `;
}

function renderRails(concept) {
  return `
    ${topBar()}
    <main class="rail-stage">
      ${preview(concept.filter)}
    </main>
    ${flashButton("rail-flash")}
    <aside class="left-rail">
      <div class="intensity vertical">+0.5</div>
      <div class="vertical-slider">${ticks()}</div>
    </aside>
    <aside class="right-rail">
      <section class="ratio-column">${ratioButtons(concept.ratio)}</section>
      <div class="filter-column">${filterDots()}</div>
    </aside>
    <section class="rail-controls">${shutterSet()}</section>
  `;
}

function renderLab(concept) {
  return `
    ${topBar()}
    <section class="lab-header">
      ${flashButton()}
      <section class="ratio-row compact">${ratioButtons(concept.ratio)}</section>
    </section>
    <main class="lab-stage">
      ${preview(concept.filter)}
    </main>
    <section class="lab-console">
      <div class="filter-ring">${filterDots()}</div>
      ${strengthBlock()}
      <div class="lab-actions">${shutterSet()}</div>
    </section>
  `;
}

function renderGrid(concept) {
  return `
    ${topBar()}
    <main class="grid-stage">
      ${preview(concept.filter)}
      ${flashButton()}
    </main>
    <section class="grid-console">
      <div class="panel ratio-panel">${ratioButtons(concept.ratio)}</div>
      <div class="panel strength-panel">${strengthBlock()}</div>
      <div class="panel strip-panel">${filterDots()}</div>
      <div class="panel action-panel">${shutterSet()}</div>
    </section>
  `;
}

function renderStack(concept) {
  return `
    ${topBar()}
    <section class="stack-top">
      ${flashButton()}
      <section class="filter-strip short">${filterDots()}</section>
    </section>
    <main class="stack-stage">
      ${preview(concept.filter)}
    </main>
    <section class="stack-panel">
      ${strengthBlock()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      <section class="stack-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderLucid(concept) {
  return `
    ${topBar()}
    <main class="lucid-stage">${preview(concept.filter)}</main>
    <section class="lucid-glass">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="filter-strip">${filterDots()}</section>
      <section class="lucid-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderOrbit(concept) {
  return `
    ${topBar()}
    <main class="orbit-stage">${preview(concept.filter)}</main>
    <section class="orbit-ring">
      ${flashButton()}
      <section class="ratio-column">${ratioButtons(concept.ratio)}</section>
      <section class="filter-column">${filterDots()}</section>
      ${strengthBlock()}
    </section>
    <section class="orbit-actions">${shutterSet()}</section>
  `;
}

function renderRibbon(concept) {
  return `
    ${topBar()}
    <section class="ribbon-top">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
    </section>
    <main class="ribbon-stage">${preview(concept.filter)}</main>
    <section class="ribbon-strip">${filterDots()}</section>
    <section class="ribbon-bottom">
      ${strengthBlock()}
      <section class="ribbon-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderSplit(concept) {
  return `
    ${topBar()}
    <main class="split-stage">${preview(concept.filter)}</main>
    <aside class="split-side">
      ${flashButton()}
      <section class="ratio-column">${ratioButtons(concept.ratio)}</section>
      <section class="filter-column">${filterDots()}</section>
    </aside>
    <section class="split-bottom">
      ${strengthBlock()}
      <section class="split-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderPrism(concept) {
  return `
    ${topBar()}
    <main class="prism-stage">${preview(concept.filter)}</main>
    <section class="prism-controls">
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="filter-strip">${filterDots()}</section>
      <section class="prism-actions">${shutterSet()}</section>
    </section>
    ${flashButton("prism-flash")}
  `;
}

function renderCinema(concept) {
  return `
    ${topBar()}
    <section class="cinema-toolbar">
      ${flashButton()}
      <section class="filter-strip">${filterDots()}</section>
    </section>
    <main class="cinema-stage">${preview(concept.filter)}</main>
    <section class="cinema-body">
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="cinema-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderWafer(concept) {
  return `
    ${topBar()}
    <main class="wafer-stage">${preview(concept.filter)}</main>
    ${flashButton("wafer-flash")}
    <section class="wafer-console">
      <section class="wafer-left">${strengthBlock()}</section>
      <section class="wafer-center">${shutterSet()}</section>
      <section class="wafer-right">
        <section class="ratio-column">${ratioButtons(concept.ratio)}</section>
        <section class="filter-column">${filterDots()}</section>
      </section>
    </section>
  `;
}

function renderVault(concept) {
  return `
    ${topBar()}
    <main class="vault-stage">${preview(concept.filter)}</main>
    <section class="vault-panel">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      <section class="filter-strip">${filterDots()}</section>
    </section>
    <section class="vault-bottom">
      ${strengthBlock()}
      <section class="vault-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderPulse(concept) {
  return `
    ${topBar()}
    <section class="pulse-bar">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
    </section>
    <main class="pulse-stage">${preview(concept.filter)}</main>
    <section class="pulse-strip">${filterDots()}</section>
    <section class="pulse-actions">${shutterSet()}</section>
  `;
}

function renderField(concept) {
  return `
    ${topBar()}
    <section class="field-top">
      <section class="filter-strip">${filterDots()}</section>
      ${flashButton()}
    </section>
    <main class="field-stage">${preview(concept.filter)}</main>
    <section class="field-kit">
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="field-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderArctic(concept) {
  return `
    ${topBar()}
    <main class="arctic-stage">${preview(concept.filter)}</main>
    <section class="arctic-panel">
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="filter-strip">${filterDots()}</section>
      <section class="arctic-actions">${shutterSet()}</section>
      ${flashButton()}
    </section>
  `;
}

function renderTide(concept) {
  return `
    ${topBar()}
    <main class="tide-stage">${preview(concept.filter)}</main>
    <section class="tide-ribbon">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      <section class="filter-strip">${filterDots()}</section>
    </section>
    <section class="tide-controls">
      ${strengthBlock()}
      <section class="tide-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderFrost(concept) {
  return `
    ${topBar()}
    <main class="frost-stage">${preview(concept.filter)}</main>
    <aside class="frost-drawer">
      ${flashButton()}
      <section class="ratio-column">${ratioButtons(concept.ratio)}</section>
      <section class="filter-column">${filterDots()}</section>
    </aside>
    <section class="frost-bottom">
      ${strengthBlock()}
      <section class="frost-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderAurora(concept) {
  return `
    ${topBar()}
    <main class="aurora-stage">${preview(concept.filter)}</main>
    <section class="aurora-arc">
      <section class="filter-strip">${filterDots()}</section>
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
    </section>
    <section class="aurora-actions">${shutterSet()}</section>
  `;
}

function renderMineral(concept) {
  return `
    ${topBar()}
    <main class="mineral-stage">${preview(concept.filter)}</main>
    <section class="mineral-stack">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="filter-strip">${filterDots()}</section>
    </section>
    <section class="mineral-actions">${shutterSet()}</section>
  `;
}

function renderPolar(concept) {
  return `
    ${topBar()}
    <main class="polar-stage">${preview(concept.filter)}</main>
    <section class="polar-console">
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      ${flashButton()}
      <section class="filter-strip">${filterDots()}</section>
      <section class="polar-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderCobalt(concept) {
  return `
    ${topBar()}
    <section class="cobalt-top">
      ${flashButton()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
    </section>
    <main class="cobalt-stage">${preview(concept.filter)}</main>
    <section class="cobalt-console">
      <section class="filter-strip">${filterDots()}</section>
      ${strengthBlock()}
      <section class="cobalt-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderMist(concept) {
  return `
    ${topBar()}
    <main class="mist-stage">${preview(concept.filter)}</main>
    <section class="mist-card">
      ${flashButton()}
      <section class="filter-strip">${filterDots()}</section>
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      ${strengthBlock()}
      <section class="mist-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderSonic(concept) {
  return `
    ${topBar()}
    <section class="sonic-header">
      <section class="filter-strip">${filterDots()}</section>
      ${flashButton()}
    </section>
    <main class="sonic-stage">${preview(concept.filter)}</main>
    <section class="sonic-controls">
      ${strengthBlock()}
      <section class="ratio-row">${ratioButtons(concept.ratio)}</section>
      <section class="sonic-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderLunar(concept) {
  return `
    ${topBar()}
    <main class="lunar-stage">${preview(concept.filter)}</main>
    <section class="lunar-orbit">
      ${flashButton()}
      <section class="ratio-column">${ratioButtons(concept.ratio)}</section>
      <section class="filter-column">${filterDots()}</section>
    </section>
    <section class="lunar-bottom">
      ${strengthBlock()}
      <section class="lunar-actions">${shutterSet()}</section>
    </section>
  `;
}

function renderConcept(key) {
  const concept = concepts[key] ?? concepts.monolith;
  document.title = `Luma UI Concept - ${concept.label}`;
  const renderers = {
    dock: renderDock,
    rails: renderRails,
    lab: renderLab,
    grid: renderGrid,
    stack: renderStack,
    lucid: renderLucid,
    orbit: renderOrbit,
    ribbon: renderRibbon,
    split: renderSplit,
    prism: renderPrism,
    cinema: renderCinema,
    wafer: renderWafer,
    vault: renderVault,
    pulse: renderPulse,
    field: renderField,
    arctic: renderArctic,
    tide: renderTide,
    frost: renderFrost,
    aurora: renderAurora,
    mineral: renderMineral,
    polar: renderPolar,
    cobalt: renderCobalt,
    mist: renderMist,
    sonic: renderSonic,
    lunar: renderLunar
  };
  document.getElementById("app").innerHTML = `
    <section class="phone ${concept.layout}" aria-label="${concept.label}">
      ${renderers[concept.layout](concept)}
    </section>
  `;
}

const params = new URLSearchParams(window.location.search);
renderConcept(params.get("concept") || "monolith");
