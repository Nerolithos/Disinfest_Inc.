extends RefCounted
## Keep Godot's Latin typeface and use an installed CJK face for Chinese.
## Automatic per-glyph fallback can intermittently return tofu in mixed labels.
static var _font: Font

static func ui_font() -> Font:
	if _font != null:
		return _font
	var latin := FontVariation.new()
	latin.base_font = ThemeDB.fallback_font
	if OS.has_feature("web"):
		latin.fallbacks = [preload("res://assets/fonts/ShiftCJK.otf")]
		_font = latin
		return _font
	var faces := OS.get_system_fonts()
	for family in ["Hiragino Sans GB", "STHeiti", "Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Noto Sans SC", "Source Han Sans SC", "WenQuanYi Zen Hei", "Arial Unicode MS"]:
		if not faces.has(family):
			continue
		var han := SystemFont.new()
		han.font_names = PackedStringArray([family])
		# Some collections map SC to a different face. Probe two known gaps.
		if not han.has_char("远".unicode_at(0)) or not han.has_char("迟".unicode_at(0)):
			continue
		latin.fallbacks = [han]
		break
	_font = latin if not latin.fallbacks.is_empty() else ThemeDB.fallback_font
	return _font
