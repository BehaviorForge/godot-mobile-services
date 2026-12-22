extends SceneTree

const Services = preload("res://addons/mobile_services/services.gd")

func _initialize() -> void:
	if Services.share_text("") or Services.review() or Services.memory_mb() != -1 or Services.thermal_state() != -1:
		quit(1)
		return
	print("Desktop fallback passed")
	quit()
