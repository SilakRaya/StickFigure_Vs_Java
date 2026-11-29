extends Node

@export var darkMode: bool = false:
	set(value):
		darkMode = value
		checker()

func checker() -> void:
	if darkMode:
		darkModeOn()
	else:
		darkModeOff()

func darkModeOn() -> void:
	print("Dark Mode Toggle ON")
	# MAIN MENU
	%Background.color =  Color("#1a1a1a")
	%Title.add_theme_color_override("font_color", Color("#1a1a1a"))
	%Demo.add_theme_color_override("font_color", Color("1a1a1a"))

func darkModeOff() -> void:
	print("Dark Mode Toggle OFF")
	# MAIN MENU
	%Background.color =  Color("ffffffff")
	%Title.add_theme_color_override("font_color", Color("ffffffff"))
	%Demo.add_theme_color_override("font_color", Color("ffffffff"))
	
