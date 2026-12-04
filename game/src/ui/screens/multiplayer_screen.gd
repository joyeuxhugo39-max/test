class_name MultiplayerScreen
extends UIScreen
## Écran Multijoueur (touche F2 ou menu Pause) : ouvrir sa partie aux autres,
## inviter des joueurs, voir qui est connecté, fermer ou quitter la session.
##
## Invitation par codes (WebRTC) en trois temps :
##   1. l'hôte crée un code d'invitation et l'envoie (messagerie, e-mail...) ;
##   2. l'invité le colle dans « Rejoindre une partie » et renvoie son code de réponse ;
##   3. l'hôte colle cette réponse ici : la connexion s'établit d'elle-même.

var _content: VBoxContainer
var _status: Label
var _invite_box: TextEdit
var _answer_box: TextEdit
var _busy := false


func _init() -> void:
	super._init()
	screen_id = "multiplayer"
	title = "Multijoueur"


func build() -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(820, 640)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)
	_status = UITheme.label("", "SmallLabel")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	Net.players_changed.connect(func() -> void:
		if visible and not _busy:
			_rebuild())


func on_open() -> void:
	_set_status("", "")
	_rebuild()


func _rebuild() -> void:
	for c in _content.get_children():
		c.queue_free()
	_invite_box = null
	_answer_box = null
	if not Net.is_active():
		_build_closed()
	elif Net.is_host():
		_build_host()
	else:
		_build_guest()


func _text(t: String, variation: String = "") -> Label:
	var l := UITheme.label(t, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(780, 0)
	_content.add_child(l)
	return l


func _set_status(t: String, kind: String) -> void:
	_status.text = t
	match kind:
		"good":
			_status.add_theme_color_override("font_color", UITheme.GOOD)
		"bad":
			_status.add_theme_color_override("font_color", UITheme.BAD)
		_:
			_status.remove_theme_color_override("font_color")


func _code_box(editable: bool) -> TextEdit:
	var t := TextEdit.new()
	t.custom_minimum_size = Vector2(780, 96)
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.editable = editable
	_content.add_child(t)
	return t


# --- Partie solo : ouvrir la session --------------------------------------------------------

func _build_closed() -> void:
	_text("JOUER À PLUSIEURS", "SubHeaderLabel")
	_text("Ouvrez votre partie pour que jusqu'à %d amis vous rejoignent avec leur propre survivant. Votre monde (zones, base, ennemis) reste le vôtre et n'est enregistré que chez vous. Les autres joueurs gardent leur personnage, leur inventaire et leur niveau d'une partie à l'autre." % (Net.MAX_PLAYERS - 1))
	if Game.mode == "hardcore":
		_text("Le mode Extrême se joue en solo.", "NoteLabel")
		return
	var rtc := UITheme.button("Ouvrir la partie par codes d'invitation", "AccentButton")
	rtc.custom_minimum_size = Vector2(0, 54)
	rtc.disabled = not Net.webrtc_available()
	rtc.pressed.connect(_open_session.bind("webrtc"))
	_content.add_child(rtc)
	if Net.webrtc_available():
		_text("Fonctionne partout sur Internet sans régler sa box : vous échangez deux codes avec votre ami (messagerie, e-mail…).", "SmallLabel")
	else:
		_text("Les codes d'invitation fonctionnent dans la version navigateur du jeu (page GitHub du projet). Sur PC, utilisez l'adresse IP ci-dessous.", "SmallLabel")
	if Net.enet_available():
		var ip := UITheme.button("Ouvrir la partie sur le réseau (adresse IP)")
		ip.custom_minimum_size = Vector2(0, 54)
		ip.pressed.connect(_open_session.bind("enet"))
		_content.add_child(ip)
		_text("Pour jouer en réseau local (même box), ou sur Internet si le port %d (UDP) est redirigé vers ce PC." % Net.PORT, "SmallLabel")


func _open_session(kind: String) -> void:
	var err := Net.host(kind)
	if err != "":
		_set_status(err, "bad")
		Audio.ui("ui_error")
		return
	get_tree().paused = false
	Events.notify.emit("Partie ouverte au multijoueur", "good")
	_set_status("Partie ouverte. Le jeu ne se met plus en pause pendant les menus.", "good")
	_rebuild()


# --- Hôte ----------------------------------------------------------------------------------------

func _build_host() -> void:
	_players_list()
	if Net.transport == "webrtc":
		_text("INVITER UN JOUEUR", "SubHeaderLabel")
		_text("1. Créez un code d'invitation et envoyez-le à votre ami. Il le colle dans « Rejoindre une partie » (menu principal).", "SmallLabel")
		var create := UITheme.button("Créer un code d'invitation", "AccentButton")
		create.disabled = Net.players.size() >= Net.MAX_PLAYERS
		create.pressed.connect(_create_invite.bind(create))
		_content.add_child(create)
		_invite_box = _code_box(false)
		_invite_box.placeholder_text = "Le code d'invitation apparaîtra ici."
		var copy := UITheme.button("Copier le code d'invitation")
		copy.pressed.connect(func() -> void:
			if _invite_box and _invite_box.text != "":
				DisplayServer.clipboard_set(_invite_box.text)
				_set_status("Code d'invitation copié.", "good"))
		_content.add_child(copy)
		_text("2. Collez ci-dessous le code de réponse que votre ami vous renvoie, puis validez.", "SmallLabel")
		_answer_box = _code_box(true)
		_answer_box.placeholder_text = "Collez ici le code de réponse (CENDRES-…)"
		var accept := UITheme.button("Valider la réponse", "AccentButton")
		accept.pressed.connect(_accept_answer)
		_content.add_child(accept)
		_text("Chaque code ne sert qu'une fois. Une invitation reste valable 10 minutes.", "SmallLabel")
	else:
		_text("ADRESSES À COMMUNIQUER", "SubHeaderLabel")
		var addrs := Net.local_addresses()
		_text("Réseau local : %s (port %d)" % [", ".join(addrs) if not addrs.is_empty() else "aucune adresse détectée", Net.PORT])
		_text("Sur Internet : votre adresse publique, avec le port %d (UDP) redirigé vers ce PC dans votre box." % Net.PORT, "SmallLabel")
	var close := UITheme.button("Fermer la session multijoueur")
	close.pressed.connect(func() -> void:
		Net.leave()
		Events.notify.emit("Session multijoueur fermée", "warn")
		_rebuild())
	_content.add_child(close)


func _create_invite(button: Button) -> void:
	if _busy:
		return
	_busy = true
	button.disabled = true
	_set_status("Préparation de l'invitation (recherche des adresses réseau)…", "")
	var code: String = await Net.create_invitation()
	_busy = false
	if not is_instance_valid(button):
		return
	button.disabled = false
	if code == "":
		_set_status("Impossible de créer une invitation (partie complète ou réseau indisponible).", "bad")
		return
	if _invite_box:
		_invite_box.text = code
	DisplayServer.clipboard_set(code)
	_set_status("Code d'invitation créé et copié dans le presse-papiers. Envoyez-le à votre ami.", "good")


func _accept_answer() -> void:
	if _answer_box == null:
		return
	var err := Net.accept_answer(_answer_box.text)
	if err != "":
		_set_status(err, "bad")
		Audio.ui("ui_error")
		return
	_answer_box.text = ""
	_set_status("Réponse acceptée : connexion en cours… Le joueur apparaîtra dans la liste.", "good")


# --- Invité ------------------------------------------------------------------------------------------

func _build_guest() -> void:
	_players_list()
	_text("Vous êtes dans la partie de %s. L'hôte choisit les voyages ; votre survivant est enregistré sur votre machine." % Net.player_name(1), "SmallLabel")
	var leave := UITheme.button("Quitter la partie (retour au menu)")
	leave.pressed.connect(func() -> void:
		SaveSystem.save_coop_character()
		Net.leave()
		Game.end_session()
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	_content.add_child(leave)


func _players_list() -> void:
	_text("JOUEURS (%d / %d)" % [Net.players.size(), Net.MAX_PLAYERS], "SubHeaderLabel")
	var ids := Net.players.keys()
	ids.sort()
	for id in ids:
		var tags := PackedStringArray()
		if int(id) == 1:
			tags.append("hôte")
		if int(id) == Net.my_id():
			tags.append("vous")
		var line := "•  %s%s" % [Net.player_name(int(id)), "  (%s)" % ", ".join(tags) if not tags.is_empty() else ""]
		_text(line)
	if Net.is_host() and Net.pending_invites() > 0:
		_text("%d invitation(s) en attente de réponse." % Net.pending_invites(), "SmallLabel")
