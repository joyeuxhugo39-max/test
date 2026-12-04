extends Node
## Multijoueur coopératif pair-à-pair (jusqu'à 4 joueurs), sans serveur dédié.
##
## Un joueur ouvre sa partie : son monde (sauvegarde, zones, ennemis) fait foi.
## Les autres la rejoignent avec leur propre survivant (inventaire, niveau,
## compétences), qui reste enregistré chez eux.
##
## Deux façons de se connecter :
##   - WebRTC, par codes à copier-coller : l'hôte crée un code d'invitation,
##     l'invité y répond par un code de réponse. Aucun serveur n'est nécessaire
##     (un serveur STUN public aide seulement à traverser les box Internet).
##     Disponible dans la version navigateur, et sur PC si l'extension officielle
##     webrtc-native de Godot est installée.
##   - ENet, par adresse IP : réseau local, ou Internet avec le port 24565 (UDP)
##     redirigé vers l'hôte. Version PC uniquement.
## Topologie en étoile : l'hôte relaie les messages entre invités.
## La synchronisation du monde est assurée par le nœud enfant Sync (NetSync).

signal players_changed
signal peer_joined(id: int, player_name: String)
signal peer_left(id: int, player_name: String)
## Invité : résultat de la poignée de main avec l'hôte.
signal join_result(ok: bool, message: String)
## Invité : la session s'est terminée (hôte parti, connexion perdue).
signal session_ended(reason: String)
signal test_message(from: int, tag: String, payload: Variant)

enum Role { NONE, HOST, GUEST }

const PROTOCOL := 1
const PORT := 24565
const MAX_PLAYERS := 4
const ICE_SERVERS := [{"urls": ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"]}]
const GATHER_TIMEOUT := 8.0

var role := Role.NONE
var transport := ""
var local_name := "Survivant"
## Joueurs de la session : id réseau -> {"name": String}. L'hôte a toujours l'id 1.
var players: Dictionary = {}
var sync: NetSync
## Dernier message de fin de session, affiché par le menu principal.
var last_message := ""
var _rtc: WebRTCMultiplayerPeer
var _invites: Dictionary = {}
var _next_rtc_id := 2
var _guest_entry: Dictionary = {}
## Version navigateur : derniers messages de discussion, pour l'état exposé à la page.
var _web_chat: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	sync = NetSync.new()
	sync.name = "Sync"
	add_child(sync)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if OS.has_feature("web"):
		players_changed.connect(_publish_web_status)
		Events.chat_message.connect(func(author: String, text: String) -> void:
			_web_chat.append([author, text])
			if _web_chat.size() > 5:
				_web_chat.pop_front()
			_publish_web_status())


## Version navigateur : expose l'état de la session dans `window.cendresStatus` (texte JSON),
## lu par le test de bout en bout (tools/web_coop_test.js). Simple propriété, aucun eval.
func _publish_web_status() -> void:
	var window: Variant = JavaScriptBridge.get_interface("window")
	if window == null:
		return
	var names: Array = []
	for id in players:
		names.append(player_name(int(id)))
	var role_name := "hôte" if is_host() else ("invité" if is_guest() else "")
	(window as Object).set("cendresStatus", JSON.stringify({
		"role": role_name, "me": local_name, "players": names, "chat": _web_chat,
	}))


# --- État ---------------------------------------------------------------------------

func is_active() -> bool:
	return role != Role.NONE


func is_host() -> bool:
	return role == Role.HOST


func is_guest() -> bool:
	return role == Role.GUEST


func my_id() -> int:
	return multiplayer.get_unique_id() if is_active() else 1


func player_name(id: int) -> String:
	return str(players.get(id, {}).get("name", "Joueur %d" % id))


## WebRTC : intégré au navigateur ; sur PC, seulement avec l'extension webrtc-native.
func webrtc_available() -> bool:
	return OS.has_feature("web") or ClassDB.class_exists("WebRTCLibPeerConnection")


func enet_available() -> bool:
	return not OS.has_feature("web")


## Adresses IPv4 locales de cette machine (à communiquer aux invités du réseau local).
func local_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out


static func clean_name(text: String) -> String:
	var n := text.strip_edges().replace("\n", " ")
	if n.length() > 16:
		n = n.substr(0, 16)
	return n if n != "" else "Survivant"


# --- Héberger ----------------------------------------------------------------------------

## Ouvre la partie en cours aux autres joueurs. kind : "webrtc" ou "enet".
## Renvoie "" en cas de succès, sinon la raison de l'échec.
func host(kind: String) -> String:
	if is_active():
		return "La partie est déjà ouverte en multijoueur."
	if not Game.active:
		return "Aucune partie en cours."
	if Game.mode == "hardcore":
		return "Le mode Extrême se joue en solo."
	if kind == "enet":
		if not enet_available():
			return "La connexion par adresse IP n'existe pas dans la version navigateur."
		var peer := ENetMultiplayerPeer.new()
		if peer.create_server(PORT, MAX_PLAYERS - 1) != OK:
			return "Impossible d'ouvrir le port %d : est-il déjà utilisé ?" % PORT
		multiplayer.multiplayer_peer = peer
	else:
		if not webrtc_available():
			return "Les codes d'invitation (WebRTC) ne sont pas disponibles sur cette plateforme."
		_rtc = WebRTCMultiplayerPeer.new()
		if _rtc.create_server() != OK:
			return "Impossible de créer la session WebRTC."
		multiplayer.multiplayer_peer = _rtc
		_next_rtc_id = 2
	transport = kind
	role = Role.HOST
	local_name = Game.player.name
	players = {1: {"name": local_name}}
	last_message = ""
	sync.on_session_started()
	players_changed.emit()
	return ""


## Crée un code d'invitation pour un nouveau joueur (WebRTC). Renvoie "" en cas d'échec.
func create_invitation() -> String:
	if not is_host() or transport != "webrtc":
		return ""
	_drop_stale_invites()
	if players.size() + _invites.size() >= MAX_PLAYERS:
		return ""
	var id := _next_rtc_id
	_next_rtc_id += 1
	var entry := _new_rtc_entry()
	if entry.is_empty():
		return ""
	_invites[id] = entry
	if _rtc.add_peer(entry["conn"], id) != OK:
		_invites.erase(id)
		return ""
	(entry["conn"] as WebRTCPeerConnection).create_offer()
	await _gather(entry)
	if entry["desc"].is_empty() or not _invites.has(id):
		_drop_invite(id)
		return ""
	return NetCode.encode({"k": "offer", "p": PROTOCOL, "id": id, "sdp": entry["desc"]["sdp"], "ice": entry["ice"], "host": local_name})


## L'hôte colle le code de réponse d'un invité. Renvoie "" si accepté, sinon l'erreur.
func accept_answer(code: String) -> String:
	if not is_host() or transport != "webrtc":
		return "La partie n'est pas ouverte par codes d'invitation."
	var d := NetCode.decode(code)
	if d.is_empty() or str(d.get("k", "")) != "answer":
		return "Ce n'est pas un code de réponse valide."
	if int(d.get("p", 0)) != PROTOCOL:
		return "L'invité utilise une autre version du jeu."
	var id := int(d.get("id", 0))
	if not _invites.has(id):
		return "Cette réponse ne correspond à aucune invitation en attente."
	var conn: WebRTCPeerConnection = _invites[id]["conn"]
	if conn.set_remote_description("answer", str(d.get("sdp", ""))) != OK:
		return "La réponse a été refusée."
	for c in d.get("ice", []):
		if c is Array and c.size() == 3:
			conn.add_ice_candidate(str(c[0]), int(c[1]), str(c[2]))
	_invites[id]["answered"] = true
	return ""


func pending_invites() -> int:
	return _invites.size()


func _drop_invite(id: int) -> void:
	if _invites.has(id):
		var conn: WebRTCPeerConnection = _invites[id]["conn"]
		_invites.erase(id)
		if _rtc and _rtc.has_peer(id):
			_rtc.remove_peer(id)
		conn.close()


## Les invitations sans réponse depuis 10 minutes sont abandonnées.
func _drop_stale_invites() -> void:
	var now := Time.get_ticks_msec()
	for id in _invites.keys():
		if now - int(_invites[id]["created"]) > 600000:
			_drop_invite(id)


# --- Rejoindre ---------------------------------------------------------------------------

## Connexion directe à l'adresse IP de l'hôte ("192.168.1.20" ou "hote:port").
func join_enet(address: String, player_name_text: String) -> String:
	if not enet_available():
		return "La connexion par adresse IP n'existe pas dans la version navigateur."
	_shutdown()
	var host_addr := address.strip_edges()
	var port := PORT
	if host_addr.count(":") == 1:
		port = host_addr.get_slice(":", 1).to_int()
		host_addr = host_addr.get_slice(":", 0)
	if host_addr == "":
		return "Indiquez l'adresse de l'hôte."
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host_addr, port) != OK:
		return "Adresse invalide."
	multiplayer.multiplayer_peer = peer
	role = Role.GUEST
	transport = "enet"
	local_name = clean_name(player_name_text)
	return ""


## Lit le code d'invitation de l'hôte et prépare le code de réponse à lui renvoyer.
## Renvoie {"code": String, "host": String} ou {"error": String}.
func join_webrtc(invite: String, player_name_text: String) -> Dictionary:
	var d := NetCode.decode(invite)
	if d.is_empty() or str(d.get("k", "")) != "offer":
		return {"error": "Ce n'est pas un code d'invitation valide."}
	if int(d.get("p", 0)) != PROTOCOL:
		return {"error": "L'hôte utilise une autre version du jeu."}
	if not webrtc_available():
		return {"error": "Les codes d'invitation (WebRTC) ne sont pas disponibles sur cette plateforme."}
	_shutdown()
	var id := int(d.get("id", 0))
	_rtc = WebRTCMultiplayerPeer.new()
	if id < 2 or _rtc.create_client(id) != OK:
		return {"error": "Code d'invitation invalide."}
	multiplayer.multiplayer_peer = _rtc
	var entry := _new_rtc_entry()
	if entry.is_empty():
		_shutdown()
		return {"error": "Impossible d'initialiser WebRTC."}
	_guest_entry = entry
	_rtc.add_peer(entry["conn"], 1)
	role = Role.GUEST
	transport = "webrtc"
	local_name = clean_name(player_name_text)
	var conn: WebRTCPeerConnection = entry["conn"]
	if conn.set_remote_description("offer", str(d.get("sdp", ""))) != OK:
		_shutdown()
		return {"error": "Code d'invitation refusé."}
	for c in d.get("ice", []):
		if c is Array and c.size() == 3:
			conn.add_ice_candidate(str(c[0]), int(c[1]), str(c[2]))
	await _gather(entry)
	if entry["desc"].is_empty() or not is_guest():
		_shutdown()
		return {"error": "Impossible de préparer la connexion."}
	return {
		"code": NetCode.encode({"k": "answer", "p": PROTOCOL, "id": id, "sdp": entry["desc"]["sdp"], "ice": entry["ice"]}),
		"host": str(d.get("host", "")),
	}


# --- WebRTC : préparation d'une connexion -----------------------------------------------------

func _new_rtc_entry() -> Dictionary:
	var conn := WebRTCPeerConnection.new()
	if conn.initialize({"iceServers": ICE_SERVERS}) != OK:
		return {}
	var entry := {"conn": conn, "desc": {}, "ice": [], "created": Time.get_ticks_msec()}
	conn.session_description_created.connect(func(type: String, sdp: String) -> void:
		conn.set_local_description(type, sdp)
		entry["desc"] = {"type": type, "sdp": sdp})
	conn.ice_candidate_created.connect(func(media: String, index: int, cname: String) -> void:
		entry["ice"].append([media, index, cname]))
	return entry


## Attend la collecte des adresses candidates (STUN) avant d'écrire le code.
func _gather(entry: Dictionary) -> void:
	var conn: WebRTCPeerConnection = entry["conn"]
	var t := 0.0
	while t < GATHER_TIMEOUT:
		await get_tree().process_frame
		t += maxf(get_process_delta_time(), 0.001)
		if entry["desc"].is_empty():
			continue
		if conn.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE:
			return
		if t > 3.0 and not (entry["ice"] as Array).is_empty():
			return


# --- Quitter -------------------------------------------------------------------------------

## Ferme la session (hôte : déconnecte tout le monde ; invité : quitte l'hôte).
func leave() -> void:
	if not is_active():
		return
	_shutdown()
	players_changed.emit()


func _shutdown() -> void:
	for id in _invites.keys():
		(_invites[id]["conn"] as WebRTCPeerConnection).close()
	_invites.clear()
	if _guest_entry.has("conn"):
		(_guest_entry["conn"] as WebRTCPeerConnection).close()
	_guest_entry = {}
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_rtc = null
	role = Role.NONE
	transport = ""
	players = {}
	sync.clear()


# --- Événements de connexion ---------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if not is_host():
		return
	_invites.erase(id)
	# Le nouveau venu doit se présenter (_hello) rapidement.
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		if is_host() and not players.has(id) and multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id))


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not players.has(id):
		return
	var n := player_name(id)
	players.erase(id)
	sync.remove_avatar(id)
	_players_update.rpc(players)
	players_changed.emit()
	peer_left.emit(id, n)
	print("[Réseau] %s a quitté la partie." % n)
	Events.notify.emit("%s a quitté la partie" % n, "warn")


func _on_connected_to_server() -> void:
	_hello.rpc_id(1, PROTOCOL, local_name)


func _on_connection_failed() -> void:
	if not is_guest():
		return
	_shutdown()
	join_result.emit(false, "Impossible de joindre l'hôte. Vérifiez l'adresse et que la partie est ouverte.")


func _on_server_disconnected() -> void:
	if not is_guest():
		return
	_shutdown()
	last_message = "La connexion avec l'hôte a été perdue."
	session_ended.emit(last_message)


# --- Poignée de main -------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _hello(protocol: int, wanted_name: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var refusal := ""
	if protocol != PROTOCOL:
		refusal = "Votre version du jeu est différente de celle de l'hôte."
	elif players.size() >= MAX_PLAYERS:
		refusal = "La partie est complète (%d joueurs)." % MAX_PLAYERS
	elif Game.world == null or not sync.can_welcome():
		refusal = "L'hôte n'est pas disponible pour le moment (voyage en cours). Réessayez."
	if refusal != "":
		_refused.rpc_id(id, refusal)
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if is_host() and multiplayer.get_peers().has(id):
				multiplayer.multiplayer_peer.disconnect_peer(id))
		return
	var n := _unique_name(clean_name(wanted_name))
	players[id] = {"name": n}
	var packed := sync.make_zone_packet()
	_welcome.rpc_id(id, players, packed[0], packed[1])
	_players_update.rpc(players)
	players_changed.emit()
	peer_joined.emit(id, n)
	print("[Réseau] %s a rejoint la partie." % n)
	Events.notify.emit("%s a rejoint la partie" % n, "good")


func _unique_name(n: String) -> String:
	var taken: Array = []
	for id in players:
		taken.append(str(players[id]["name"]))
	var out := n
	var i := 2
	while taken.has(out):
		out = "%s %d" % [n, i]
		i += 1
	return out


@rpc("authority", "call_remote", "reliable")
func _refused(reason: String) -> void:
	_shutdown()
	join_result.emit(false, reason)


@rpc("authority", "call_remote", "reliable")
func _welcome(list: Dictionary, packet: PackedByteArray, size: int) -> void:
	players = list
	local_name = player_name(my_id())
	print("[Réseau] Connecté à l'hôte sous le nom %s." % local_name)
	players_changed.emit()
	join_result.emit(true, "")
	sync.begin_guest(packet, size)


@rpc("authority", "call_remote", "reliable")
func _players_update(list: Dictionary) -> void:
	if not is_guest():
		return
	var me := my_id()
	for id in list:
		if not players.has(id) and id != me:
			Events.notify.emit("%s a rejoint la partie" % str(list[id]["name"]), "good")
	for id in players:
		if not list.has(id):
			Events.notify.emit("%s a quitté la partie" % str(players[id]["name"]), "warn")
			sync.remove_avatar(id)
	players = list
	players_changed.emit()


# --- Messages de test (tests automatisés à plusieurs instances) -----------------------------------

func send_test(tag: String, payload: Variant = null) -> void:
	if is_active():
		_test.rpc(tag, payload)


@rpc("any_peer", "call_remote", "reliable")
func _test(tag: String, payload: Variant) -> void:
	test_message.emit(multiplayer.get_remote_sender_id(), tag, payload)
