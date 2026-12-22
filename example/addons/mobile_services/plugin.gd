@tool
extends EditorPlugin

class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "MobileServices"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["res://addons/mobile_services/MobileServices.aar"])

var exporter := AndroidExport.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
