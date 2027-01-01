extends RefCounted
class_name Progress
## Which missions are done and with how many stars, kept on the device.

const PATH := "user://progress.cfg"

static var _file: ConfigFile

static func _load() -> ConfigFile:
	if _file == null:
		_file = ConfigFile.new()
		_file.load(PATH)
	return _file

static func stars(mission: int) -> int:
	return _load().get_value("missions", str(mission), 0)

static func done(mission: int) -> bool:
	return stars(mission) > 0

## Keeps the best result.
static func record(mission: int, count: int) -> void:
	_load().set_value("missions", str(mission), maxi(count, stars(mission)))
	_file.save(PATH)

static func forget() -> void:
	_file = ConfigFile.new()
	_file.save(PATH)
