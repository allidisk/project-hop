extends DemoCard
## Shown at every launch of the demo build: what this is and what it isn't.


func _init() -> void:
	heading = "EARLY ACCESS DEMO"
	lines = [
		["Thanks for checking out %s!" % Game.WORKING_TITLE, 46],
		["This is a very early, one-song demo. It's here so you can get your hands on the game and get a real feel for it, and decide whether it's something you'd want to buy.", 32],
		["\"%s\" is a working title. The finished game will have a different name." % Game.WORKING_TITLE, 32],
		["Everything here is a work in progress: mechanics, art, music, characters and menus are all subject to change.", 32],
		[Game.DEMO_LABEL, 26, PaperUI.FAINT],
	]


func _ready() -> void:
	if not Game.DEMO:
		Game.goto.call_deferred(Game.MENU_SCENE)
		return
	super._ready()
