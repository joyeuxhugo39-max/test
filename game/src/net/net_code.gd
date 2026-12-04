class_name NetCode
extends RefCounted
## Codes d'invitation / de réponse échangés entre joueurs (copier-coller).
##
## Une connexion WebRTC a besoin d'échanger une « offre » puis une « réponse »
## (description de session + adresses réseau candidates). Faute de serveur, ces
## données sont compressées et encodées en un texte que les joueurs se transmettent
## par la messagerie de leur choix.

const PREFIX := "CENDRES-"


static func encode(data: Dictionary) -> String:
	var raw := JSON.stringify(data).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return "%s%d.%s" % [PREFIX, raw.size(), Marshalls.raw_to_base64(packed)]


## Décode un code collé (espaces et retours à la ligne ignorés). Renvoie {} si invalide.
static func decode(text: String) -> Dictionary:
	var clean := ""
	for ch in text:
		if ch not in [" ", "\n", "\r", "\t"]:
			clean += ch
	if not clean.begins_with(PREFIX):
		return {}
	clean = clean.substr(PREFIX.length())
	var dot := clean.find(".")
	if dot <= 0:
		return {}
	var size := clean.substr(0, dot).to_int()
	if size <= 0 or size > 200000:
		return {}
	var packed := Marshalls.base64_to_raw(clean.substr(dot + 1))
	if packed.is_empty():
		return {}
	var raw := packed.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != size:
		return {}
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}
