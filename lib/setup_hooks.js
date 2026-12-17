// Add or remove termainder's hooks in the text of a Claude Code settings.json.
// Pure: JSON text in, JSON text out. Run by lib/setup.zsh with
//   osascript -l JavaScript setup_hooks.js <merge|unmerge|normalize|list> <json text> [hook path]
// Any problem throws, which osascript turns into a non-zero exit and a message on stderr.
var EVENTS = ["UserPromptSubmit", "Stop", "Notification"];
var MARK = "/integrations/claude-code/termainder-hook";

function isObject(x) { return x !== null && typeof x === "object" && !Array.isArray(x); }
function ours(h) { return isObject(h) && typeof h.command === "string" && h.command.slice(-MARK.length) === MARK; }

// scrub: drop our entries from one event's groups. With a hook path, the first of ours is
// kept in place (updated to that path) so a rerun changes nothing and keeps your order.
function scrub(groups, hook) {
  var placed = false, out = [];
  groups.forEach(function (g) {
    if (!isObject(g) || !Array.isArray(g.hooks)) { out.push(g); return; }
    var kept = [], changed = false;
    g.hooks.forEach(function (h) {
      if (!ours(h)) { kept.push(h); return; }
      if (hook && !placed) { h.command = hook; placed = true; kept.push(h); } else { changed = true; }
    });
    if (changed && kept.length === 0) return;
    g.hooks = kept;
    out.push(g);
  });
  return { groups: out, placed: placed };
}

function run(argv) {
  var mode = argv[0], text = argv[1] || "", hook = argv[2];
  var root = text.trim() === "" ? {} : JSON.parse(text);
  if (!isObject(root)) throw new Error("settings.json is not a JSON object");
  if (root.hooks !== undefined && !isObject(root.hooks)) throw new Error("\"hooks\" in settings.json is not an object");
  var hooks = root.hooks === undefined ? {} : root.hooks;
  var removed = false;

  if (mode === "merge") {
    EVENTS.forEach(function (ev) {
      var groups = hooks[ev] === undefined ? [] : hooks[ev];
      if (!Array.isArray(groups)) throw new Error("hooks." + ev + " in settings.json is not a list");
      var r = scrub(groups, hook);
      if (!r.placed) r.groups.push({ hooks: [{ type: "command", command: hook }] });
      hooks[ev] = r.groups;
    });
    root.hooks = hooks;
  } else if (mode === "unmerge") {
    Object.keys(hooks).forEach(function (ev) {
      if (!Array.isArray(hooks[ev])) return;
      var r = scrub(hooks[ev], null);
      if (JSON.stringify(r.groups) === JSON.stringify(hooks[ev])) return;
      removed = true;
      if (r.groups.length === 0) delete hooks[ev]; else hooks[ev] = r.groups;
    });
    if (removed && Object.keys(hooks).length === 0) delete root.hooks;
  } else if (mode === "normalize") {
    // only validates and re-indents
  } else if (mode === "list") {
    // our entries as "event<TAB>command" lines, for doctor
    var lines = [];
    EVENTS.forEach(function (ev) {
      (Array.isArray(hooks[ev]) ? hooks[ev] : []).forEach(function (g) {
        if (isObject(g) && Array.isArray(g.hooks)) g.hooks.forEach(function (h) { if (ours(h)) lines.push(ev + "\t" + h.command); });
      });
    });
    return lines.join("\n");
  } else {
    throw new Error("unknown mode " + mode);
  }
  return JSON.stringify(root, null, 2);
}
