extends CenterContainer

const Services = preload("res://addons/mobile_services/services.gd")

func _ready() -> void:
	var column := VBoxContainer.new()
	add_child(column)
	var label := Label.new()
	column.add_child(label)
	label.text = "Native services unavailable on this platform"
	if Services.supports(&"memory_mb"):
		label.text = "Process memory %d MiB · Thermal state %d" % [Services.memory_mb(), Services.thermal_state()]
	var share := Button.new()
	share.text = "Share a message"
	share.disabled = not Services.supports(&"share_text")
	share.pressed.connect(func(): Services.share_text("Hello from Godot!"))
	column.add_child(share)
	var review := Button.new()
	review.text = "Request a review / open store listing"
	review.disabled = not Services.supports(&"review")
	review.pressed.connect(Services.review)
	column.add_child(review)
