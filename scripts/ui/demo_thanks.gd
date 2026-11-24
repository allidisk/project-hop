extends DemoCard
## After clearing the demo's story song.


func _init() -> void:
	heading = "THANKS FOR PLAYING!"
	lines = [
		["That's the whole demo for now.", 46],
		["More songs and more of Hop's story are planned for the full game.", 32],
		["Until then, you can chase a better grade in FREEPLAY, or try going DOPE and freestyling for the whole song.", 32],
		["Remember: %s is a working title, and everything you played is still subject to change." % Game.WORKING_TITLE, 28, PaperUI.FAINT],
	]
	footer = "A / Enter  back to the title"
