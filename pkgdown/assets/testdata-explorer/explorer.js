/* gsm Test Data Explorer: loads data-* release CSVs from the explorer-data branch. */
(function () {
  "use strict";

  // The explorer-data branch is a history-less copy of each release's CSVs.
  // raw.githubusercontent.com allows cross-origin reads; release downloads don't.
  const DATA_URL = "https://raw.githubusercontent.com/Gilead-Public/gsm.datasim/explorer-data/";
  const PAGE_SIZE = 50;

  const $ = (id) => document.getElementById(id);
  const el = (tag, attrs, ...kids) => {
    const node = document.createElement(tag);
    Object.entries(attrs || {}).forEach(([k, v]) => {
      if (k === "onclick") node.onclick = v;
      else if (k === "class") node.className = v;
      else node.setAttribute(k, v);
    });
    kids.flat().forEach((k) => node.append(k instanceof Node ? k : String(k ?? "")));
    return node;
  };

  const state = { releases: [], loaded: {}, current: null, level: "site", dataset: "overview" };

  function setStatus(msg, isError) {
    $("status").textContent = msg || "";
    $("status").className = isError ? "error" : "";
  }

  // ---- Data branch ------------------------------------------------------

  async function getData(path, as) {
    let res;
    try {
      res = await fetch(DATA_URL + path);
    } catch (e) {
      throw new Error("Could not reach " + DATA_URL + path + " (" + e.message + ").");
    }
    if (!res.ok) throw new Error("Request failed (" + res.status + "): " + DATA_URL + path);
    return as === "json" ? res.json() : res.text();
  }

  async function listReleases() {
    const index = await getData("releases.json", "json");
    return (index.releases || [])
      .filter((r) => r.tag && r.tag.startsWith("data-"))
      .sort((a, b) => b.created.localeCompare(a.created));
  }

  // ---- Release loading ---------------------------------------------------

  async function loadRelease(tag) {
    if (state.loaded[tag]) return state.loaded[tag];
    const rel = state.releases.find((r) => r.tag === tag);
    if (!rel) throw new Error("Unknown release " + tag);
    setStatus("Loading " + tag + " (" + rel.files.length + " tables)...");
    const [snapshot, ...texts] = await Promise.all(
      [getData(tag + "/snapshot.json", "json")].concat(rel.files.map((f) => getData(tag + "/" + f)))
    );
    const tables = {};
    rel.files.forEach((f, i) => {
      const parsed = Papa.parse(texts[i], { header: true, dynamicTyping: true, skipEmptyLines: true });
      tables[f.replace(/\.csv$/, "")] = { rows: parsed.data, columns: parsed.meta.fields || [] };
    });
    const out = { tag, release: rel, snapshot, tables };
    state.loaded[tag] = out;
    return out;
  }

  // ---- Group levels -----------------------------------------------------

  const LEVELS = ["site", "country", "study"];

  // Site tables have no suffix; others end in `_country` / `_study`.
  function tableName(dataset, level) {
    return level === "site" ? dataset : dataset + "_" + level;
  }

  function datasetsFor(data, level) {
    return Object.keys(data.tables)
      .filter((n) => {
        const m = n.match(/_(country|study)$/);
        return (m ? m[1] : "site") === level;
      })
      .map((n) => n.replace(/_(country|study)$/, ""))
      .sort();
  }

  // ---- Column summaries -------------------------------------------------

  function summarizeColumn(rows, col) {
    let missing = 0, nNum = 0, nBool = 0;
    const distinct = new Set();
    const examples = [];
    for (const r of rows) {
      const v = r[col];
      if (v === null || v === undefined || v === "" || v === "NA") { missing++; continue; }
      if (typeof v === "number") nNum++;
      else if (typeof v === "boolean") nBool++;
      if (distinct.size < 10001) distinct.add(v);
      if (examples.length < 3 && !examples.includes(v)) examples.push(v);
    }
    const present = rows.length - missing;
    let type = "character";
    if (present === 0) type = "empty";
    else if (nNum === present) type = "numeric";
    else if (nBool === present) type = "logical";
    else if (examples.every((e) => /^\d{4}-\d{2}-\d{2}/.test(String(e)))) type = "date";
    return {
      column: col, type,
      missing: rows.length ? (100 * missing / rows.length).toFixed(1) + "%" : "-",
      distinct: distinct.size > 10000 ? ">10000" : distinct.size,
      examples: examples.join(", ")
    };
  }

  // ---- Rendering --------------------------------------------------------

  function kv(rows) {
    return el("table", { class: "meta" }, rows.map(([k, v]) => el("tr", {}, el("td", {}, k), el("td", {}, v))));
  }

  function packageTable(snapshot) {
    const pkgs = snapshot.packages || {};
    return el("table", {},
      el("tr", {}, ["Package", "Version", "SHA"].map((h) => el("th", {}, h))),
      Object.keys(pkgs).sort().map((n) => el("tr", {},
        el("td", {}, n), el("td", {}, pkgs[n].version || "-"), el("td", {}, (pkgs[n].remote_sha || "-").slice(0, 10)))));
  }

  function renderOverview() {
    const data = state.loaded[state.current];
    const s = data.snapshot;
    const names = datasetsFor(data, state.level);
    $("view").replaceChildren(
      el("h2", {}, data.tag),
      kv([
        ["Created", s.created || data.release.created],
        ["Fingerprint", (s.key || "").replace(/^sha256:/, "")],
        ["Release", el("a", { href: data.release.url, target: "_blank", rel: "noopener" }, data.release.url)],
        ["Download", el("a", { href: data.release.url.replace("/tag/", "/download/") + "/" + data.tag + ".zip" }, data.tag + ".zip")]
      ]),
      el("h3", {}, "Packages"),
      packageTable(s),
      el("h3", {}, "Datasets (" + state.level + " level)"),
      el("table", {},
        el("tr", {}, ["Dataset", "Rows", "Columns"].map((h) => el("th", {}, h))),
        names.map((d) => {
          const t = data.tables[tableName(d, state.level)];
          return el("tr", {}, el("td", {}, d), el("td", {}, t.rows.length.toLocaleString()), el("td", {}, t.columns.length));
        }))
    );
  }

  function renderTable(name) {
    const t = state.loaded[state.current].tables[name];
    const view = $("view");
    const ui = { tab: "data", sortCol: null, sortDir: 1, search: "", page: 0 };

    function draw() {
      const tabs = el("div", { class: "tabs" },
        el("button", { class: ui.tab === "data" ? "active" : "", onclick: () => { ui.tab = "data"; draw(); } }, "Data"),
        el("button", { class: ui.tab === "schema" ? "active" : "", onclick: () => { ui.tab = "schema"; draw(); } }, "Schema"));
      const header = [el("h2", {}, name), el("p", {}, t.rows.length.toLocaleString() + " rows x " + t.columns.length + " columns"), tabs];

      if (ui.tab === "schema") {
        const cols = ["column", "type", "missing", "distinct", "examples"];
        view.replaceChildren(...header, el("table", {},
          el("tr", {}, cols.map((c) => el("th", {}, c))),
          t.columns.map((c) => { const s = summarizeColumn(t.rows, c); return el("tr", {}, cols.map((k) => el("td", {}, s[k]))); })));
        return;
      }

      let rows = t.rows;
      if (ui.search) {
        const q = ui.search.toLowerCase();
        rows = rows.filter((r) => t.columns.some((c) => String(r[c] ?? "").toLowerCase().includes(q)));
      }
      if (ui.sortCol) {
        const c = ui.sortCol, d = ui.sortDir;
        rows = rows.slice().sort((x, y) => {
          const a = x[c], b = y[c];
          if (a === b) return 0;
          if (a === null || a === undefined) return 1;
          if (b === null || b === undefined) return -1;
          return (a < b ? -1 : 1) * d;
        });
      }
      const pages = Math.max(1, Math.ceil(rows.length / PAGE_SIZE));
      ui.page = Math.min(ui.page, pages - 1);
      const pageRows = rows.slice(ui.page * PAGE_SIZE, (ui.page + 1) * PAGE_SIZE);
      const search = el("input", { type: "search", placeholder: "Search all columns", value: ui.search });
      search.oninput = () => { ui.search = search.value; ui.page = 0; draw(); search.focus(); };
      const controls = el("div", { class: "controls" }, search,
        el("button", { onclick: () => { if (ui.page > 0) { ui.page--; draw(); } } }, "Prev"),
        "Page " + (ui.page + 1) + " of " + pages + " (" + rows.length.toLocaleString() + " rows)",
        el("button", { onclick: () => { if (ui.page < pages - 1) { ui.page++; draw(); } } }, "Next"));
      view.replaceChildren(...header, controls, el("table", {},
        el("tr", {}, t.columns.map((c) => el("th", {
          onclick: () => { ui.sortDir = ui.sortCol === c ? -ui.sortDir : 1; ui.sortCol = c; draw(); }
        }, c + (ui.sortCol === c ? (ui.sortDir > 0 ? " \u25B2" : " \u25BC") : "")))),
        pageRows.map((r) => el("tr", {}, t.columns.map((c) => el("td", {}, r[c] ?? ""))))));
      const s = view.querySelector("input[type=search]");
      if (document.activeElement !== s && ui.search) s.focus();
    }
    draw();
  }

  // ---- Navigation -------------------------------------------------------

  function updateUrl() {
    const p = new URLSearchParams();
    p.set("release", state.current);
    p.set("level", state.level);
    p.set("dataset", state.dataset);
    history.replaceState(null, "", "?" + p.toString());
  }

  // Rebuild the Dataset menu for the current level, keeping the selection if available.
  function render() {
    const data = state.loaded[state.current];
    const names = datasetsFor(data, state.level);
    if (state.dataset !== "overview" && !names.includes(state.dataset)) state.dataset = "overview";
    $("dataset").replaceChildren(...["overview"].concat(names).map((d) => el("option", { value: d }, d)));
    $("dataset").value = state.dataset;
    $("level").value = state.level;
    updateUrl();
    if (state.dataset === "overview") renderOverview();
    else renderTable(tableName(state.dataset, state.level));
  }

  async function show() {
    try {
      await loadRelease(state.current);
      setStatus("");
      render();
    } catch (e) {
      setStatus(e.message, true);
    }
  }

  async function init() {
    const params = new URLSearchParams(location.search);
    setStatus("Listing releases...");
    try {
      state.releases = await listReleases();
    } catch (e) {
      setStatus(e.message, true);
      return;
    }
    if (!state.releases.length) { setStatus("No data releases found.", true); return; }
    $("release").append(...state.releases.map((r) =>
      el("option", { value: r.tag }, r.tag + " (" + r.created.slice(0, 10) + ")")));
    $("level").append(...LEVELS.map((l) => el("option", { value: l }, l)));
    const has = (t) => state.releases.some((r) => r.tag === t);
    state.current = has(params.get("release")) ? params.get("release") : state.releases[0].tag;
    state.level = LEVELS.includes(params.get("level")) ? params.get("level") : "site";
    state.dataset = params.get("dataset") || "overview";
    $("release").value = state.current;
    $("release").onchange = () => { state.current = $("release").value; show(); };
    $("level").onchange = () => { state.level = $("level").value; render(); };
    $("dataset").onchange = () => { state.dataset = $("dataset").value; render(); };
    show();
  }

  init();
})();
