"use strict";

const $ = id => document.getElementById(id);
const state = { csrf: "", games: [], appid: "", gameName: "", profiles: [], current: null, steamUser: "", toastTimer: null };

function notify(message, error = false) {
  const toast = $("toast");
  toast.textContent = message;
  toast.className = "toast show" + (error ? " error" : "");
  window.clearTimeout(state.toastTimer);
  state.toastTimer = window.setTimeout(() => { toast.className = "toast"; }, error ? 7000 : 4200);
}
function safeText(value) {
  return String(value || "").replaceAll("&", "&amp;").replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;").replaceAll('"', "&quot;").replaceAll("'", "&#39;");
}
async function request(path, options) {
  const response = await fetch(path, options);
  const data = await response.json();
  if (!response.ok) throw new Error(data.error || "Request failed");
  return data;
}
async function action(payload) {
  return request("/api/action", {
    method: "POST",
    headers: {"Content-Type": "application/json", "X-ProtonVault-Token": state.csrf},
    body: JSON.stringify(payload)
  });
}
function selectedUser() { return $("steamUser").value; }
function qs(params) { return new URLSearchParams(params).toString(); }

async function reload() {
  try {
    const data = await request("/api/state");
    state.csrf = data.csrf;
    state.games = data.games;
    const user = selectedUser();
    const users = $("steamUser");
    users.replaceChildren();
    const auto = document.createElement("option"); auto.value = ""; auto.textContent = "Auto-detect";
    users.append(auto);
    data.users.forEach(id => {
      const o = document.createElement("option"); o.value = id; o.textContent = id;
      users.append(o);
    });
    users.value = data.users.includes(user) ? user : "";
    $("gameCount").textContent = String(data.games.length);
    renderGames();
    if (state.appid) await loadGame(state.appid);
  } catch (error) { notify(error.message, true); }
}
function renderGames() {
  const container = $("games");
  container.replaceChildren();
  const search = $("search").value.trim().toLowerCase();
  state.games.filter(game => (game.name + " " + game.appid).toLowerCase().includes(search))
    .forEach(game => {
      const button = document.createElement("button");
      button.className = "game-item" + (state.appid === game.appid ? " selected" : "");
      const symbol = game.name.trim().split(/\s+/).slice(0, 2).map(s => s[0]).join("").toUpperCase();
      button.innerHTML = '<span class="game-icon">' + safeText(symbol) + '</span><span class="game-label">'
        + safeText(game.name) + '<span class="game-sub">' + safeText(game.appid)
        + ' · ' + game.presets + ' preset' + (game.presets === 1 ? '' : 's') + '</span></span>';
      button.addEventListener("click", () => loadGame(game.appid));
      container.append(button);
    });
}
function resetEditor() {
  $("presetName").value = "";
  $("launchOptions").value = state.current?.launch_options || "";
  $("compatTool").value = state.current?.compat_tool || "";
  $("exeName").value = "";
}
async function loadGame(appid) {
  try {
    state.appid = appid;
    const game = state.games.find(g => g.appid === appid);
    state.gameName = game ? game.name : "Steam game " + appid;
    $("crumb").textContent = state.gameName.toUpperCase();
    $("heroAppid").textContent = "APPID " + appid;
    $("gameTitle").textContent = state.gameName;
    $("empty").classList.add("hidden");
    $("workspace").classList.remove("hidden");
    let response = await request("/api/game?" + qs({appid, steam_user: selectedUser()}));
    state.profiles = response.presets;
    state.current = response.current;
    $("presetCount").textContent = String(state.profiles.length);
    $("activeStatus").textContent = response.current_error ? "Unavailable" : "Detected";
    $("activeStatus").title = response.current_error || "";
    if (response.current_error) notify(response.current_error, true);
    resetEditor();
    renderPresets();
    renderGames();
  } catch (error) { notify(error.message, true); }
}
function renderPresets() {
  const list = $("presetList");
  list.replaceChildren();
  if (!state.profiles.length) {
    const empty = document.createElement("div");
    empty.className = "no-presets";
    empty.innerHTML = '<div style="font-size:30px;color:#a38bfc">◇</div><strong>No presets yet</strong>'
      + '<p>Capture your current Steam configuration or create a new preset on the left.</p>';
    list.append(empty);
    return;
  }
  state.profiles.forEach(p => {
    const card = document.createElement("div");
    card.className = "preset-card";
    let created = "Saved preset";
    try { if (p.created_at) created = new Date(p.created_at).toLocaleString(); } catch (_) {}
    const preview = p.launch_options || "(No launch options)";
    card.innerHTML =
      '<div class="preset-title"><span class="preset-gem">◇</span><strong>' + safeText(p.name) + '</strong></div>' +
      '<div class="preset-date">' + safeText(created) + '</div>' +
      '<div class="preset-preview" title="' + safeText(preview) + '">' + safeText(preview) + '</div>' +
      '<div class="preset-tags">' +
      (p.compat_tool ? '<span class="tag">' + safeText(p.compat_tool) + '</span>' : '') +
      (p.executable_name ? '<span class="tag">EXE · ' + safeText(p.executable_name) + '</span>' : '') +
      '</div><div class="preset-actions">' +
      '<button class="primary-btn" data-do="apply">Apply Tool</button><button data-do="copy">Copy Launch Options</button>' +
      '<button class="subtle-btn" data-do="edit">Load into editor</button>' +
      '<button class="subtle-btn" data-do="export">Export</button>' +
      '<button class="danger-btn" data-do="delete">Delete</button></div>';
    card.querySelectorAll("button").forEach(button => button.addEventListener("click", () => onPreset(button.dataset.do, p)));
    list.append(card);
  });
}
async function onPreset(verb, preset) {
  try {
    if (verb === "edit") {
      $("presetName").value = preset.name + " (copy)";
      $("launchOptions").value = preset.launch_options;
      $("compatTool").value = preset.compat_tool;
      $("exeName").value = preset.executable_name;
      $("presetName").focus();
      notify("Loaded into editor. Save creates a separate preset.");
    } else if (verb === "copy") {
      await navigator.clipboard.writeText(preset.launch_options);
      notify("Paste into Steam Properties → General → Launch Options.");
    } else if (verb === "apply") {
      const answer = window.confirm('Apply "' + preset.name + '" to ' + state.gameName
        + '?\n\nClose Steam completely before continuing. ProtonVault will back up changed files. '
        + 'Launch options are protected. Copy and paste them manually in Steam.');
      if (!answer) return;
      const result = await action({action:"apply", appid:state.appid, id:preset.id, steam_user:selectedUser()});
      notify("Compatibility tool applied. Launch options unchanged. " + result.backups.length + " backup file(s) created. Restart Steam and paste saved launch options manually.");
      await loadGame(state.appid);
    } else if (verb === "export") {
      window.location.href = "/api/export?" + qs({appid:state.appid, id:preset.id, token:state.csrf});
    } else if (verb === "delete") {
      if (!window.confirm('Delete "' + preset.name + '"? This will not change Steam settings.')) return;
      await action({action:"delete", appid:state.appid, id:preset.id});
      await reload();
      notify("Preset removed from your vault.");
    }
  } catch (error) { notify(error.message, true); }
}
async function save(captureLive = false) {
  if (!state.appid) return;
  const name = $("presetName").value.trim();
  if (!name) { $("presetName").focus(); notify("Enter a preset name first.", true); return; }
  const exe = $("exeName").value.trim();
  if (exe.includes("/") || exe.includes("\\")) { notify("Executable must be a filename, not a path.", true); return; }
  try {
    const payload = {action:captureLive ? "capture" : "save", appid:state.appid,
      game_name:state.gameName, name, steam_user:selectedUser(),
      launch_options:$("launchOptions").value, compat_tool:$("compatTool").value.trim(),
      executable_name:exe};
    await action(payload);
    await reload();
    notify(captureLive ? "Current Steam settings captured." : "Preset saved in your vault.");
  } catch (error) { notify(error.message, true); }
}
async function importFile(file) {
  if (!file || !state.appid) return;
  try {
    if (file.size > 200000) throw Error("The JSON preset is too large.");
    const parsed = JSON.parse(await file.text());
    if (String(parsed.appid) !== state.appid) {
      if (!window.confirm("This preset belongs to AppID " + parsed.appid
        + ". Import it for AppID " + state.appid + " instead?")) return;
    }
    await action({action:"import", appid:state.appid, preset:parsed});
    await reload(); notify("Preset imported. It has not been applied.");
  } catch (error) { notify(error.message, true); }
}
function addGame() {
  const id = window.prompt("Enter the numeric Steam AppID:");
  if (id === null) return;
  if (!/^[1-9]\d{0,11}$/.test(id)) { notify("Enter a valid Steam AppID.", true); return; }
  if (!state.games.find(g => g.appid === id)) {
    const name = window.prompt("Game name (display only):", "Steam game " + id);
    if (name === null) return;
    state.games.push({appid:id, name:name.trim() || "Steam game " + id, presets:0});
  }
  loadGame(id);
}
document.addEventListener("DOMContentLoaded", () => {
  $("search").addEventListener("input", renderGames);
  $("reload").addEventListener("click", reload);
  $("addGame").addEventListener("click", addGame);
  $("resetEditor").addEventListener("click", resetEditor);
  $("steamUser").addEventListener("change", () => { if (state.appid) loadGame(state.appid); });
  $("save").addEventListener("click", () => save(false));
  $("capture").addEventListener("click", () => save(true));
  $("import").addEventListener("click", () => $("importFile").click());
  $("importFile").addEventListener("change", event => {
    importFile(event.target.files[0]); event.target.value = "";
  });
  reload();
});
