extends SceneTree
## Both the legacy roll and the new seeded schedule are evaluated directly.
const FIRST := 392101
const CHECKPOINTS := [1,2,5,10]
const WET := ["POOL","SUBMERGED"]
var total := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(valid: bool, what: String) -> void:
	total+=1
	if not valid:
		failed+=1
		if failed<16:
			printerr("EARLY WATER: ",what)

func _run() -> void:
	var version: String = root.get_node("GameState").GENERATOR_VERSION
	var added := 0
	var natural_single := 0
	var trimmed := 0
	var dry_no_repeat := 0
	var inserts: Array[Dictionary] = []
	var replacements: Array[Dictionary] = []
	var checkpoints: Array[Dictionary] = []
	for seed in range(FIRST,FIRST+512):
		var legacy: Array[String] = [""]
		var wet_floors: Array[int] = []
		for n in range(1,11):
			var old := FloorThemes.pick_theme_for_floor(n,SeedRNG.new(seed,n,version))
			legacy.append(old)
			if old in WET:
				wet_floors.append(n)
		var next := FloorThemes.early_expedition_schedule(seed,version)
		_check(next==FloorThemes.early_expedition_schedule(seed,version),"seed identical before any floor loads")
		var mismatches: Array[int] = []
		var wet_count := 0
		for floor_n in range(1,11):
			wet_count+=int(next[floor_n] in WET)
			if legacy[floor_n]!=next[floor_n]:
				mismatches.append(floor_n)
		_check(wet_count<=1,"there can never be two natural water floors before 10F")
		for n in CHECKPOINTS:
			_check(next[n]==legacy[n],"locked tutorial, supply and boss milestones unchanged")
			if seed-FIRST<16:
				checkpoints.append({"seed":seed,"floor":n,"theme":legacy[n]})
		if wet_floors.size()==1:
			natural_single+=1
			_check(mismatches.is_empty(),"single-water lineups retain every original role")
		elif wet_floors.size()>1:
			trimmed+=1
			_check(mismatches==wet_floors.slice(1),"preserve the earliest native water; replace only the later native water")
			var usages := {}
			for old in legacy:
				usages[old]=int(usages.get(old,0))+1
			for n in mismatches:
				var label := next[n]
				var least := 11
				for dry in FloorThemes.STANDARD_ROTATION:
					if dry not in WET:
						least=mini(least,int(usages.get(dry,0)))
				_check(label in FloorThemes.STANDARD_ROTATION and label not in WET
					and int(usages.get(label,0))==least,"replacement is a least-used eligible dry theme")
				usages[label]=int(usages.get(label,0))+1
				if replacements.size()<24:
					replacements.append({"seed":seed,"floor":n,"theme":label})
		else:
			var can_swap := false
			for floor_n in range(3,10):
				if floor_n not in CHECKPOINTS and legacy.slice(1,floor_n).count(legacy[floor_n])==1:
					can_swap=true
					break
			if not can_swap:
				dry_no_repeat+=1
				_check(mismatches.is_empty(),"dry lineups without an eligible repeat stay intact")
				continue
			added+=1
			_check(mismatches.size()==1,"dry lineups with an eligible repeat receive exactly one substitution, seed "+str(seed))
			if not mismatches.is_empty():
				var at: int = mismatches[0]
				_check(at not in CHECKPOINTS and next[at]=="POOL","protected floors stay and new water is shallow")
				_check(legacy.slice(1,at).count(legacy[at])==1,"replace specifically a second occurrence, not a fresh theme")
				if inserts.size()<24:
					inserts.append({"seed":seed,"floor":at,"theme":"POOL"})
	var gen := load("res://src/pcg/FloorGenerator.gd")
	for spec in inserts+replacements+checkpoints:
		var bp: FloorBlueprint=gen.generate_floor(spec.seed,spec.floor,version)
		_check(bp.theme_id==spec.theme,"actual FloorGenerator keeps announced theme through geometry retries")
		_check(bp.verification.bfs_ok and bp.verification.exit_reachable and bp.verification.key_order_valid
			and bp.verification.spawn_safe,"changed and protected floors still have legal progression")
	for chosen: String in WET:
		_check(gen.generate_floor(FIRST,3,version,chosen).theme_id==chosen,"forced preview is outside the natural schedule")
	_check(added>20 and natural_single>20 and trimmed>20,"audited all three early lineup patterns")
	print("EARLY WATER STATS: %d added one; %d retained one; %d reduced to one; %d dry no-repeat unchanged" %
		[added,natural_single,trimmed,dry_no_repeat])
	print("EARLY WATER SCHEDULE %d/%d" % [total-failed,total])
	quit(0 if failed==0 else 1)
