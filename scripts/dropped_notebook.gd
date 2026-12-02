class_name DroppedNotebook
extends Area3D

var owner_name: String = ""
var note_content: String = ""

func _ready() -> void:
	_build_crafted_leather_notebook()

func _build_crafted_leather_notebook() -> void:
	var placeholder := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if placeholder:
		placeholder.visible = false
	if get_node_or_null("CraftedNotebookVisual"):
		return

	var vis := Node3D.new()
	vis.name = "CraftedNotebookVisual"
	add_child(vis)

	var leather_mat := StandardMaterial3D.new()
	leather_mat.albedo_color = Color(0.24, 0.12, 0.07)
	leather_mat.roughness = 0.78

	var cover := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.32, 0.036, 0.24)
	cover.mesh = cbox
	cover.position = Vector3(0.0, 0.018, 0.0)
	cover.material_override = leather_mat
	vis.add_child(cover)

	var pages := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(0.29, 0.026, 0.215)
	pages.mesh = pbox
	pages.position = Vector3(0.012, 0.032, 0.0)
	pages.material_override = SanLutoLowPolyCraft.get_linen_mat()
	vis.add_child(pages)

	var clasp := MeshInstance3D.new()
	var clbox := BoxMesh.new()
	clbox.size = Vector3(0.045, 0.042, 0.055)
	clasp.mesh = clbox
	clasp.position = Vector3(0.155, 0.028, 0.0)
	clasp.material_override = SanLutoLowPolyCraft.get_antique_brass_mat()
	vis.add_child(clasp)

	var ribbon_mat := StandardMaterial3D.new()
	ribbon_mat.albedo_color = Color(0.72, 0.14, 0.18)
	ribbon_mat.roughness = 0.85
	var bookmark := MeshInstance3D.new()
	var bmbox := BoxMesh.new()
	bmbox.size = Vector3(0.024, 0.008, 0.14)
	bookmark.mesh = bmbox
	bookmark.position = Vector3(0.04, 0.012, 0.15)
	bookmark.rotation_degrees.y = 14.0
	bookmark.material_override = ribbon_mat
	vis.add_child(bookmark)

	var glint := OmniLight3D.new()
	glint.position = Vector3(0.0, 0.25, 0.0)
	glint.light_color = Color(1.0, 0.78, 0.36)
	glint.light_energy = 0.45
	glint.omni_range = 1.8
	vis.add_child(glint)

func setup(p_owner: String, p_content: String) -> void:
	owner_name = p_owner
	note_content = p_content

# Appelé quand un joueur vivant interagit (touche E) avec le carnet
func get_readable_text() -> String:
	return "--- Carnet de %s ---\n\n%s" % [owner_name, note_content]

# Option de sabotage pour les rôles maléfiques (touche F : arracher les pages)
@rpc("any_peer", "call_local", "reliable")
func request_destroy() -> void:
	if not multiplayer.is_server():
		return
	_rpc_destroy.rpc()

@rpc("authority", "call_local", "reliable")
func _rpc_destroy() -> void:
	queue_free()
