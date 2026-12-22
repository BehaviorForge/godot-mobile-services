@tool
extends EditorPlugin

class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "MobileServices"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		var libs := PackedStringArray(["res://addons/mobile_services/MobileServices.aar"])
		if _google():
			libs.append("res://addons/mobile_services/BFGoogleServices.aar")
		return libs

	func _google() -> bool:
		return ProjectSettings.get_setting("mobile_services/android/google", false)

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		if not _google():
			return PackedStringArray()
		return PackedStringArray([
			"com.android.billingclient:billing:8.0.0",
			"com.google.android.gms:play-services-games-v2:21.0.0",
			"com.google.firebase:firebase-analytics:22.5.0",
			"com.google.firebase:firebase-crashlytics:19.4.4",
		])

var exporter := AndroidExport.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
