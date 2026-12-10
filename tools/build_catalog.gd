extends SceneTree

## Builds the game's card catalog (data/scryfall/catalog.jsonl) from Scryfall's "Oracle Cards" bulk file.
## Same job as tools/fetch_scryfall.py, but it needs only Godot, keeps every face's rules (double-faced, split and adventure
## cards), and leaves out cards that are not part of the game (art cards, tokens, emblems, planes, schemes, vanguards).
##
## Usage: godot --headless --path . -s res://tools/build_catalog.gd -- --src=<oracle-cards.jsonl.gz> [--out=res://data/scryfall]
##   --src  the bulk file (default D:/AetherfoldData/scryfall/oracle-cards.jsonl.gz, which fetch_scryfall.py downloads)
##   --out  the folder to write catalog.jsonl and meta.json into (default res://data/scryfall)
##   --keep the previous catalog (default: the one already in --out). Its cards that the new bulk file no longer has (Scryfall
##          retired the Alchemy "A-" versions, for example) are carried over, marked "not_in_bulk", so a saved deck that names
##          one still finds it. Nothing is dropped silently: meta.json counts them. --drop-missing leaves them out.

const SKIP_LAYOUTS := ["art_series", "token", "double_faced_token", "emblem", "vanguard", "scheme", "planar", "reversible_card"]


func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var src := "D:/AetherfoldData/scryfall/oracle-cards.jsonl.gz"
	var out_dir := "res://data/scryfall"
	var keep_path := ""
	var drop_missing := false
	for a in OS.get_cmdline_user_args():
		var s := str(a)
		if s.begins_with("--src="):
			src = s.substr(6)
		elif s.begins_with("--out="):
			out_dir = s.substr(6)
		elif s.begins_with("--keep="):
			keep_path = s.substr(7)
		elif s == "--drop-missing":
			drop_missing = true
	if keep_path == "":
		keep_path = out_dir.path_join("catalog.jsonl")
	## The previous catalog, read before anything is written (the output may be the same file).
	var previous: Array = []
	if not drop_missing and FileAccess.file_exists(keep_path):
		var pf := FileAccess.open(keep_path, FileAccess.READ)
		while pf != null and not pf.eof_reached():
			var pl := pf.get_line().strip_edges()
			if pl == "":
				continue
			var pr: Variant = JSON.parse_string(pl)
			if pr is Dictionary:
				previous.append(pr)
		if pf != null:
			pf.close()
	if not FileAccess.file_exists(src):
		print("BUILD no bulk file at ", src)
		quit(1)
		return
	var packed := FileAccess.get_file_as_bytes(src)
	var raw := packed.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		print("BUILD could not unzip ", src)
		quit(1)
		return
	var text := raw.get_string_from_utf8()
	raw = PackedByteArray()
	DirAccess.make_dir_recursive_absolute(out_dir)
	var out := FileAccess.open(out_dir.path_join("catalog.jsonl"), FileAccess.WRITE)
	if out == null:
		print("BUILD cannot write to ", out_dir)
		quit(1)
		return
	var resolver := ScryfallResolver.new()
	var kept := 0
	var skipped := 0
	var multi := 0
	var seen := {}
	for line in text.split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		if not (parsed is Dictionary):
			continue
		var card: Dictionary = parsed
		## (double-sided Role tokens are filed under the "flip" layout: a "Token ..." type line gives them away)
		if str(card.get("layout", "normal")) in SKIP_LAYOUTS or str(card.get("type_line", "")).begins_with("Token "):
			skipped += 1
			continue
		var row: Dictionary = resolver._normalize_api_card(card)
		if (row.get("faces", []) as Array).size() >= 2:
			multi += 1
		seen[_key(row)] = true
		out.store_line(JSON.stringify(row))
		kept += 1
	## Cards of the previous catalog the bulk file no longer lists: kept, and marked.
	var carried: Array = []
	for old in previous:
		var od: Dictionary = old
		if seen.has(_key(od)) or str(od.get("layout", "normal")) in SKIP_LAYOUTS or str(od.get("type_line", "")).begins_with("Token "):
			continue
		od["not_in_bulk"] = true
		out.store_line(JSON.stringify(od))
		carried.append(str(od.get("name", "")))
		seen[_key(od)] = true
	out.close()
	var meta := {
		"source": "scryfall", "bulk_type": "oracle_cards", "built_by": "tools/build_catalog.gd",
		"built_at": Time.get_datetime_string_from_system(true),
		"card_count": kept + carried.size(), "from_bulk": kept, "carried_over": carried.size(), "multi_face_cards": multi,
		"skipped_layouts": SKIP_LAYOUTS,
	}
	var mf := FileAccess.open(out_dir.path_join("meta.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify(meta, "  "))
	mf.close()
	print("BUILD kept=%d carried_over=%d multi_face=%d skipped=%d -> %s" % [kept, carried.size(), multi, skipped, out_dir])
	if not carried.is_empty():
		print("BUILD carried over (not in the bulk file any more): ", ", ".join(PackedStringArray(carried.slice(0, 12))), " ..." if carried.size() > 12 else "")
	quit(0)


## A card's identity across catalog builds: its Oracle id (the same card in every printing), else its name.
static func _key(row: Dictionary) -> String:
	var oid := str(row.get("oracle_id", ""))
	return oid if oid != "" else "name:" + str(row.get("name", "")).to_lower()
