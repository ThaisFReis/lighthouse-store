extends Node
## Tiny localisation helper: text lives next to the code that uses it.
## `p("pt text", "en text")` picks by the current language; `s(dict)` does the same for data tables.

signal language_changed

var lang := "pt"


func _ready() -> void:
	lang = detect(OS.get_locale_language())


## Portuguese locales get pt-BR, everything else gets English (DEC-005, DEC-024).
func detect(locale_language: String) -> String:
	return "pt" if locale_language.to_lower().begins_with("pt") else "en"


func set_lang(l: String) -> void:
	if l != lang:
		lang = l
		language_changed.emit()


func p(pt: String, en: String) -> String:
	return pt if lang == "pt" else en


func s(d: Dictionary, args: Dictionary = {}) -> String:
	var text: String = d.get(lang, d.get("en", ""))
	return text.format(args) if args.size() > 0 else text
