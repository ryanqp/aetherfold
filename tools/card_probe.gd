extends SceneTree

## Loads cards by name from the shipped catalog and prints each Oracle line with whether the engine reads it, and optionally
## the abilities it became. Usage:
##   godot --headless --path . -s res://tools/card_probe.gd -- --names="Rescue Skiff|Arrest" [--dump]
##   godot --headless --path . -s res://tools/card_probe.gd -- --file=<names.txt> [--dump]   (one name per line)

func _initialize() -> void:
	var names: Array = []
	var dump := false
	for a in OS.get_cmdline_user_args():
		var s := str(a)
		if s.begins_with("--names="):
			for n in s.substr(8).split("|"):
				if str(n).strip_edges() != "":
					names.append(str(n).strip_edges())
		elif s.begins_with("--file="):
			var nf := FileAccess.open(s.substr(7), FileAccess.READ)
			while nf != null and not nf.eof_reached():
				var l := nf.get_line().strip_edges()
				if l != "":
					names.append(l)
		elif s == "--dump":
			dump = true
	var want := {}
	for n in names:
		want[str(n).to_lower()] = true
	var mem := CatalogSource.Memory.new()
	var f := FileAccess.open("res://data/scryfall/catalog.jsonl", FileAccess.READ)
	while f != null and not f.eof_reached():
		var raw := f.get_line()
		if raw == "":
			continue
		var r: Variant = JSON.parse_string(raw)
		if not (r is Dictionary):
			continue
		var full := str((r as Dictionary).get("name", ""))
		if want.has(full.to_lower()) or want.has(full.split(" // ")[0].to_lower()):
			mem.add(r)
			mem.by_name[CatalogSource.Memory._norm(full.split(" // ")[0])] = r
	var db := CardDatabase.new()
	db.setup(mem)
	var clean := 0
	for n in names:
		var def := db.definition_for(str(n))
		if def == null:
			print("?? not in catalog: ", n)
			continue
		var bad := 0
		var rows: Array = db.line_status(def)
		for st in rows:
			if not bool((st as Dictionary).read):
				bad += 1
		if bad == 0:
			clean += 1
		print("== %s%s" % [def.name, "" if bad == 0 else "   (%d unread)" % bad])
		for st2 in rows:
			print("  %s %s" % ["ok " if bool((st2 as Dictionary).read) else "-- ", str((st2 as Dictionary).line)])
		## A modal line is unread when any one mode is: show each bullet ("•") on its own.
		if bad > 0 and def.oracle_text.contains("•"):
			for raw in OracleIr.normalize(def).split("\n"):
				var bl := str(raw).strip_edges()
				if not bl.begins_with("•"):
					continue
				var btext := bl.substr(1).strip_edges()
				var rx := RegEx.create_from_string("^[A-Z][A-Za-z' ,!?-]{0,40} — (.+)$")
				var nm := rx.search(btext)
				if nm != null:
					btext = nm.get_string(1)
				var rd := OracleIr.new()
				rd._self_it = true
				print("     mode %s %s" % ["ok " if rd._read_effects(btext) else "-- ", btext])
		if dump:
			var all_abs: Array = []
			for face in def.all_faces():
				all_abs.append_array((face as CardDefinition).abilities)
			for ab in all_abs:
				var a := ab as Ability
				print("     [%s] %s" % [str(a.kind), str(a.text)])
				if not a.trigger.is_empty():
					print("        trigger ", JSON.stringify(a.trigger))
				if not a.restrictions.is_empty():
					print("        restrictions ", JSON.stringify(a.restrictions))
				if not a.targets.is_empty():
					print("        targets ", JSON.stringify(a.targets))
				if not a.static_spec.is_empty():
					print("        static ", JSON.stringify(a.static_spec))
				for fx in a.effects:
					print("        ", str((fx as AbilityEffect).kind), " ", JSON.stringify((fx as AbilityEffect).params))
	print("clean %d of %d" % [clean, names.size()])
	quit(0)
