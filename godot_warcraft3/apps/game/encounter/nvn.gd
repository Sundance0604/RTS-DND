extends Node

const Draft = preload("draft.gd")
const Arena = preload("main.tscn")
var current:Node
var lineup := []
var switching := false

func _ready() -> void:
	if "--classic" in OS.get_cmdline_user_args():
		start_match([])
	else:
		show_draft()

func clear_screen() -> void:
	if current:
		remove_child(current)
		current.queue_free()
	switching=false

func show_draft() -> void:
	clear_screen()
	var view := Draft.new()
	if not lineup.is_empty(): view.teams=lineup.duplicate(true)
	view.enter.connect(request_match)
	current=view
	add_child(current)

func request_match(data:Array) -> void:
	if switching: return
	switching=true
	call_deferred("start_match",data)

func start_match(data:Array) -> void:
	clear_screen()
	var arena= Arena.instantiate()
	if not data.is_empty():
		lineup=data.duplicate(true)
		arena.game.configure(lineup)
	arena.back_to_draft.connect(return_to_draft)
	current=arena
	add_child(arena)

func return_to_draft() -> void:
	if switching: return
	switching=true
	current.game.paused=true
	call_deferred("show_draft")
