extends RefCounted

# Resolve by capability so desktop tests and partial exports remain usable.
static func provider(method: StringName) -> Object:
	for id in ["MobileServices", "BFMobileAnalytics", "BFGoogleServices"]:
		if Engine.has_singleton(id):
			var native := Engine.get_singleton(id)
			if native.has_method(method):
				return native
	return null

static func supports(method: StringName) -> bool:
	return provider(method) != null

static func invoke(method: StringName, args: Array = [], fallback: Variant = null) -> Variant:
	var native := provider(method)
	if native == null:
		return fallback
	return native.callv(method, args)

static func share_text(text: String) -> bool:
	if text.strip_edges().is_empty() or not supports(&"share_text"):
		return false
	var result: Variant = invoke(&"share_text", [text])
	return result == null or bool(result)

static func review() -> bool:
	return bool(invoke(&"review", [], false))

static func memory_mb() -> int:
	return int(invoke(&"memory_mb", [], -1))

static func thermal_state() -> int:
	return int(invoke(&"thermal_state", [], -1))
