extends SceneTree

const Services = preload("res://addons/mobile_services/services.gd")

class Fake extends Object:
	var received := ""
	func share_text(text: String) -> bool:
		received = text
		return true

	func memory_mb() -> int:
		return 17

	func poll() -> String:
		return "ready"

func _initialize() -> void:
	if Services.share_text("") or Services.review() or Services.memory_mb() != -1 or Services.thermal_state() != -1:
		quit(1)
		return
	print("Desktop fallback passed")
	var fake := Fake.new()
	Engine.register_singleton("MobileServices", fake)
	var ok := Services.memory_mb() == 17 and not Services.share_text("   ") and fake.received.is_empty()
	ok = ok and Services.share_text("Hi") and fake.received == "Hi" and not Services.supports(&"review")
	Engine.unregister_singleton("MobileServices")
	Engine.register_singleton("BFGoogleServices", fake)
	ok = ok and Services.invoke(&"poll") == "ready" and Services.invoke(&"unknown", [], 42) == 42
	Engine.unregister_singleton("BFGoogleServices")
	fake.free()
	if ok:
		print("Native dispatch passed")
	quit(0 if ok else 1)
