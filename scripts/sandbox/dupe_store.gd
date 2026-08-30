extends RefCounted
class_name DupeStore

## THE DUPES SHELF — a named contraption on disk, in `user://dupes/`, that
## survives the process that made it.
##
## =====================================================================
##  WHAT THIS IS, AND WHAT IT DELIBERATELY IS NOT
## =====================================================================
## Garry's Mod's spawn menu has a Dupes tab and this game had every part of one
## except the shelf: `SandboxState.capture_assembly()` already walks the whole
## constraint graph out from one prop and returns the exact Dictionary
## `SandboxState.restore()` rebuilds a working machine from (that is how the
## Duplicator's clipboard works, and how a pasted cart drove 99.8% of the
## original's distance), and `Sandbox.save_slot()` already writes a Dictionary
## of that shape to `user://` as JSON. **This file is the join, and almost
## nothing else.** It does not know what a weld is, it has no second opinion
## about what a wheel's fields are, and it cannot produce a machine the tools
## could not have built — because every byte it writes came out of the one
## serialiser and every byte it reads goes straight back into it.
##
## A DUPE IS NOT A SAVE SLOT. A slot is the WORLD: every prop, the ragdolls, and
## (since version 3) the sun, the weather and gravity, and loading one REPLACES
## what is in front of you. A dupe is one MACHINE, anchored on its own footprint,
## and pasting one ADDS it to the world where you are pointing. That is why the
## two live in different directories with different formats rather than sharing
## one: `Sandbox.load_slot()` wipes the yard, and a Dupes tab that wiped the yard
## every time you placed a cart would be a trap rather than a feature.
##
## =====================================================================
##  THE FORMAT IS VERSIONED TWICE, AND BOTH HALVES ARE LOAD-BEARING
## =====================================================================
## A dupe file carries TWO version numbers and refuses on either:
##
##   * `dupe_version` — THIS file's wrapper: the name, the key, the timestamp,
##     the part/link counts, the footprint size, and where the payload sits.
##     Bumped when the wrapper's own shape changes.
##   * `state_version` — `SandboxState.VERSION` at the moment of capture, copied
##     out of the payload so a reader can refuse it WITHOUT parsing the payload.
##     Bumped by the serialiser, whose format has already moved 1 -> 2 -> 3 in
##     this project, and whose props' MASSES have moved twice on top of that.
##
## A reader that finds a number it does not know **refuses the whole file** and
## says so on the tile, exactly as `Sandbox.load_slot()` refuses a stale slot.
## The alternative — restoring the half of it that still parses — is how you get
## a cart with three wheels and no explanation, and the shelf is precisely where
## a player will keep something for months across a dozen builds.
##
## THE SHELF STAYS READABLE WHEN ONE FILE IS NOT. `list()` never throws a
## corrupt or stale entry away and never hides it: the row comes back with
## `ok = false` and a `why`, so the tab can draw it greyed with the reason on it
## and the player can delete it. A tab that silently listed four of five dupes
## would be lying about what is on the disk, which is the one thing a shelf must
## not do.
##
## =====================================================================
##  THE THUMBNAIL IS A FILE, NOT A RENDER
## =====================================================================
## `<key>.png` beside `<key>.json`, written once at save time. It has to be a
## file: after a restart the machine it depicts does not exist in the world any
## more, so there is nothing left to render it FROM. It is player data in
## `user://` (like a save slot and like `yard_seen_controls.cfg`), not a shipped
## asset, so hard pipeline rule 1 — every asset regenerable from a Blender
## script — is not what governs it; the rule that governs it is that deleting
## the whole directory must cost nothing but the shelf, which it does.
##
## =====================================================================
##  EVERYTHING IS STATIC
## =====================================================================
## Same argument `SpawnCatalog` makes: static state on a `class_name` script is
## process-global without an edit to project.godot, which two agents working in
## parallel would both rewrite. The only state kept is a header cache keyed on
## the file's modification time, so the spawn menu can rebuild its grid every
## frame without re-parsing a 40-prop JSON every frame.

const DIR := "user://dupes"
const EXT := ".json"
const THUMB := ".png"

## The wrapper's own version. See the header.
const VERSION := 1

## How long a name may be, in characters, before the field stops accepting them.
## The same 22 the spawn menu's filter box uses.
const NAME_MAX := 22

## key -> {"mtime": int, "head": Dictionary}
static var _heads: Dictionary = {}
## key -> ImageTexture
static var _thumbs: Dictionary = {}


# =====================================================================
#  paths and names
# =====================================================================
## A display name as it lands on disk. `Sandbox.slot_key()` and not a second
## copy of it: "My Cart!" and "my_cart" must be the same shelf entry here for
## exactly the reason they are the same save slot there, and one sanitiser means
## one answer to "can this name walk out of its own directory".
static func key_for(wanted: String) -> String:
	return Sandbox.slot_key(wanted)


static func path_for(key: String) -> String:
	return "%s/%s%s" % [DIR, key, EXT]


static func thumb_path(key: String) -> String:
	return "%s/%s%s" % [DIR, key, THUMB]


static func exists(key: String) -> bool:
	return FileAccess.file_exists(path_for(key))


## The next unused "dupe N", so clicking Save with an empty name always works
## and never silently overwrites the last one.
static func suggested_name() -> String:
	var n := 1
	while exists(key_for("dupe %d" % n)) and n < 500:
		n += 1
	return "dupe %d" % n


# =====================================================================
#  write
# =====================================================================
## Put one captured assembly on the shelf. `data` is exactly what
## `SandboxState.capture_assembly()` returned — anchor-relative, no session ids,
## no velocities — and it is written through UNCHANGED. `thumb` may be null.
##
## Returns {"ok": bool, "key": String, "why": String}.
static func save(display_name: String, data: Dictionary, thumb: Image = null,
		size: Vector3 = Vector3.ZERO) -> Dictionary:
	var name := display_name.strip_edges()
	if name == "":
		name = suggested_name()
	var key := key_for(name)
	var props: Array = data.get("props", [])
	if props.is_empty():
		return {"ok": false, "key": key, "why": "nothing to save"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var wrapper := {
		"dupe_version": VERSION,
		"state_version": int(data.get("version", 0)),
		"key": key,
		"name": name,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"parts": props.size(),
		"links": (data.get("links", []) as Array).size(),
		"size": [size.x, size.y, size.z],
		"data": data,
	}
	var f := FileAccess.open(path_for(key), FileAccess.WRITE)
	if f == null:
		return {"ok": false, "key": key, "why": "cannot write %s" % path_for(key)}
	f.store_string(JSON.stringify(wrapper, "  "))
	f.close()
	if thumb != null and thumb.get_width() > 0:
		thumb.save_png(thumb_path(key))
	# Both caches, because a re-save under the same name must not leave the tab
	# drawing the old part count and the old picture.
	_heads.erase(key)
	_thumbs.erase(key)
	return {"ok": true, "key": key, "why": ""}


static func erase(key: String) -> bool:
	if not exists(key):
		return false
	var d := DirAccess.open(DIR)
	if d == null:
		return false
	d.remove(key + EXT)
	if FileAccess.file_exists(thumb_path(key)):
		d.remove(key + THUMB)
	_heads.erase(key)
	_thumbs.erase(key)
	return true


# =====================================================================
#  read
# =====================================================================
## Every dupe on disk, newest first, as header rows:
##   {key, name, parts, links, saved_at, size, ok, why}
##
## Never parses a payload it does not have to and never throws a row away — see
## the header. Cached on the file's modification time.
static func list() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if not f.ends_with(EXT):
			continue
		out.append(head(f.substr(0, f.length() - EXT.length())))
	out.sort_custom(func(a, b): return String(a["saved_at"]) > String(b["saved_at"]))
	return out


static func count() -> int:
	return list().size()


## One header row. Reads the file only when its mtime has moved.
static func head(key: String) -> Dictionary:
	var p := path_for(key)
	var mtime := int(FileAccess.get_modified_time(p))
	var c: Dictionary = _heads.get(key, {})
	if not c.is_empty() and int(c.get("mtime", -1)) == mtime:
		return c["head"]
	var h := _read_head(key, p)
	_heads[key] = {"mtime": mtime, "head": h}
	return h


static func _read_head(key: String, p: String) -> Dictionary:
	var row := {"key": key, "name": key, "parts": 0, "links": 0,
			"saved_at": "", "size": Vector3.ZERO, "ok": false, "why": ""}
	var text := FileAccess.get_file_as_string(p)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		row["why"] = "not readable"
		return row
	var w: Dictionary = parsed
	row["name"] = String(w.get("name", key))
	row["parts"] = int(w.get("parts", 0))
	row["links"] = int(w.get("links", 0))
	row["saved_at"] = String(w.get("saved_at", ""))
	var s: Array = w.get("size", [0.0, 0.0, 0.0])
	if s.size() == 3:
		row["size"] = Vector3(float(s[0]), float(s[1]), float(s[2]))
	var dv := int(w.get("dupe_version", 0))
	var sv := int(w.get("state_version", 0))
	if dv != VERSION:
		row["why"] = "dupe format v%d, this build reads v%d" % [dv, VERSION]
		return row
	if sv != SandboxState.VERSION:
		row["why"] = "saved by world format v%d, this build reads v%d" \
				% [sv, SandboxState.VERSION]
		return row
	row["ok"] = true
	return row


## The payload, ready for `SandboxState.rebase()` + `Sandbox.paste()`.
## Returns {} for anything `head()` would have refused, so a caller cannot paste
## a file the tab is drawing as unreadable.
static func read(key: String) -> Dictionary:
	var h := head(key)
	if not bool(h.get("ok", false)):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_for(key)))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var payload: Variant = (parsed as Dictionary).get("data", null)
	if typeof(payload) != TYPE_DICTIONARY:
		return {}
	return payload as Dictionary


## The saved picture, or null. Cached; `ImageTexture` because the tab draws it
## exactly the way `SpawnThumbs` hands it a prop tile's texture.
static func thumb_texture(key: String) -> Texture2D:
	if _thumbs.has(key):
		return _thumbs[key]
	var p := thumb_path(key)
	if not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	if img.load(p) != OK or img.get_width() <= 0:
		return null
	var tex := ImageTexture.create_from_image(img)
	_thumbs[key] = tex
	return tex


## Only for tests and for the day a file is written behind our back.
static func forget_cache() -> void:
	_heads.clear()
	_thumbs.clear()
