class_name SanLutoEmoteSystem
extends RefCounted

# Catalogue & cinématique 3P/1P des 8 émotes subversives et ridicules de San Luto.

enum EmoteId {
	DOIGT_D_HONNEUR = 0,
	BRAS_D_HONNEUR = 1,
	TWERK_MACABRE = 2,
	POULE_POSSEDEE = 3,
	PIED_DE_NEZ = 4,
	FAUSSE_AGONIE = 5,
	DANSE_LOMBRIC = 6,
	CRACHAT_MEPRIS = 7
}

const EMOTES := [
	{
		"id": EmoteId.DOIGT_D_HONNEUR,
		"short": "DOUBLE DOIGT",
		"title": "Double Doigt d'Honneur",
		"sub": "Salutation républicaine ciblée",
		"duration": 2.6,
		"sfx": "bird_pump",
		"speech": ""
	},
	{
		"id": EmoteId.BRAS_D_HONNEUR,
		"short": "BRAS D'HONNEUR",
		"title": "Bras d'Honneur Claqué",
		"sub": "Réponse sèche au Kiosque",
		"duration": 2.2,
		"sfx": "arm_slap",
		"speech": ""
	},
	{
		"id": EmoteId.TWERK_MACABRE,
		"short": "TWERK MICTLÁN",
		"title": "Twerk du Mictlán",
		"sub": "Offrande dorsale insolente",
		"duration": 3.2,
		"sfx": "twerk_bass",
		"speech": ""
	},
	{
		"id": EmoteId.POULE_POSSEDEE,
		"short": "LA POULE",
		"title": "La Poule Possédée",
		"sub": "Danse de panique indigne",
		"duration": 3.0,
		"sfx": "chicken_cluck",
		"speech": "¡Cot-cot-cot-codèk !"
	},
	{
		"id": EmoteId.PIED_DE_NEZ,
		"short": "PIED DE NEZ",
		"title": "Pied de Nez & Fesse",
		"sub": "Nananère de haut niveau",
		"duration": 2.8,
		"sfx": "mock_boing",
		"speech": ""
	},
	{
		"id": EmoteId.FAUSSE_AGONIE,
		"short": "MORT TELENOVELA",
		"title": "Mort de Telenovela",
		"sub": "Agonie… puis coup d'œil",
		"duration": 3.2,
		"sfx": "drama_thud",
		"speech": "¡Ay, mi corazón…!"
	},
	{
		"id": EmoteId.DANSE_LOMBRIC,
		"short": "VER DE MEZCAL",
		"title": "Ver sous Mezcal",
		"sub": "Ondulation de kermesse",
		"duration": 3.2,
		"sfx": "wiggle_whoosh",
		"speech": ""
	},
	{
		"id": EmoteId.CRACHAT_MEPRIS,
		"short": "CRACHAT MÉPRIS",
		"title": "Crachat de Mépris",
		"sub": "Ptui + époussetage chic",
		"duration": 2.1,
		"sfx": "spit_ptui",
		"speech": ""
	}
]

static func get_emote_info(emote_id: int) -> Dictionary:
	if emote_id >= 0 and emote_id < EMOTES.size():
		return EMOTES[emote_id]
	return EMOTES[0]

static func get_emote_duration(emote_id: int) -> float:
	return float(get_emote_info(emote_id).get("duration", 2.4))

static func get_first_person_camera_offset(emote_id: int, t: float, duration: float) -> Dictionary:
	var u := clampf(t / maxf(0.1, duration), 0.0, 1.0)
	var fade := smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.86, u)
	var dy := 0.0
	var rot := Vector3.ZERO

	match emote_id:
		EmoteId.DOIGT_D_HONNEUR:
			var pump := sin(t * 25.0)
			dy = 0.025 * absf(pump) * fade
			rot = Vector3(deg_to_rad(3.5 + 3.0 * pump), deg_to_rad(6.0 * sin(t * 6.5)), deg_to_rad(4.0 * sin(t * 8.0))) * fade
		EmoteId.BRAS_D_HONNEUR:
			var snap := smoothstep(0.16, 0.24, t) * exp(-maxf(0.0, t - 0.22) * 8.0)
			var bump := sin(maxf(0.0, t - 0.35) * 18.0) * smoothstep(0.35, 0.55, t)
			dy = 0.03 * snap + 0.015 * bump * fade
			rot = Vector3(deg_to_rad(4.5 * snap + 2.5 * bump), deg_to_rad(-3.0 * snap), deg_to_rad(4.0 * snap)) * fade
		EmoteId.TWERK_MACABRE:
			var bounce := sin(t * 48.0)
			dy = (-0.42 + 0.055 * absf(bounce)) * fade
			rot = Vector3(deg_to_rad(-16.0 + 5.5 * bounce), deg_to_rad(10.0 * sin(t * 10.0)), deg_to_rad(8.5 * cos(t * 24.0))) * fade
		EmoteId.POULE_POSSEDEE:
			var peck := pow(maxf(0.0, sin(t * 20.0)), 2.0)
			dy = (-0.16 * absf(sin(t * 14.0))) * fade
			rot = Vector3(deg_to_rad(-18.0 * peck + 6.0), deg_to_rad(14.0 * sin(t * 7.5)), deg_to_rad(12.0 * cos(t * 21.0))) * fade
		EmoteId.PIED_DE_NEZ:
			var sway := sin(t * 10.5)
			dy = 0.03 * absf(sway) * fade
			rot = Vector3(deg_to_rad(4.0 * sin(t * 16.0)), deg_to_rad(8.0 * sway), deg_to_rad(9.0 * sway)) * fade
		EmoteId.FAUSSE_AGONIE:
			if t < 0.75:
				var k := smoothstep(0.0, 0.75, t)
				dy = lerpf(0.0, -1.24, k * k)
				rot = Vector3(deg_to_rad(38.0 * k), deg_to_rad(24.0 * sin(t * 7.0)), deg_to_rad(28.0 * k))
			elif t < 2.35:
				var wiggle := sin((t - 0.75) * 14.0)
				dy = -1.24 + (0.28 * smoothstep(1.65, 2.25, t))
				rot = Vector3(deg_to_rad(lerpf(38.0, 6.0, smoothstep(1.65, 2.25, t))), deg_to_rad(10.0 * wiggle), deg_to_rad(lerpf(22.0, 4.0, smoothstep(1.65, 2.25, t))))
			else:
				var up_u := smoothstep(2.35, duration, t)
				dy = lerpf(-0.96, 0.0, up_u)
				rot = Vector3(deg_to_rad(lerpf(6.0, 0.0, up_u)), 0.0, deg_to_rad(lerpf(4.0, 0.0, up_u)))
		EmoteId.DANSE_LOMBRIC:
			var w1 := sin(t * 8.5)
			var w2 := sin(t * 17.0)
			dy = (-0.08 + 0.09 * absf(w2)) * fade
			rot = Vector3(deg_to_rad(7.0 * w2), deg_to_rad(12.0 * w1), deg_to_rad(16.0 * w1)) * fade
		EmoteId.CRACHAT_MEPRIS:
			var snap_spit := smoothstep(0.28, 0.36, t) * exp(-maxf(0.0, t - 0.36) * 10.0)
			var recoil := smoothstep(0.05, 0.25, t) * (1.0 - smoothstep(0.26, 0.42, t))
			dy = (0.04 * recoil - 0.05 * snap_spit) * fade
			rot = Vector3(deg_to_rad(11.0 * recoil - 26.0 * snap_spit), deg_to_rad(-18.0 * snap_spit), deg_to_rad(7.0 * snap_spit)) * fade

	return {"dy": dy, "rot": rot}

static func apply_third_person_emote_pose(
	skel: Skeleton3D,
	emote_id: int,
	t: float,
	duration: float,
	hips_stand_pos: Vector3,
	scale_mult: float
) -> void:
	if not skel:
		return
	var u := clampf(t / maxf(0.1, duration), 0.0, 1.0)
	var fade := smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.86, u)

	var hips_off := Vector3.ZERO
	var hips_rot := Vector3.ZERO
	var spine_rot := Vector3.ZERO
	var spine2_rot := Vector3.ZERO
	var head_rot := Vector3.ZERO

	var l_arm := Vector3(deg_to_rad(3.0), deg_to_rad(6.0), deg_to_rad(-70.0))
	var r_arm := Vector3(deg_to_rad(5.0), deg_to_rad(-9.0), deg_to_rad(68.0))
	var l_fore := Vector3(deg_to_rad(4.0), deg_to_rad(-30.0), deg_to_rad(-2.0))
	var r_fore := Vector3(deg_to_rad(14.0), deg_to_rad(43.0), deg_to_rad(13.0))
	var l_hand := Vector3.ZERO
	var r_hand := Vector3.ZERO
	var l_uleg := Vector3.ZERO
	var r_uleg := Vector3.ZERO
	var l_leg := Vector3.ZERO
	var r_leg := Vector3.ZERO

	match emote_id:
		EmoteId.DOIGT_D_HONNEUR:
			var pump := sin(t * 25.0)
			hips_off = Vector3(0.0, -0.05 * scale_mult * absf(sin(t * 8.0)), 0.0)
			hips_rot = Vector3(deg_to_rad(-8.0), deg_to_rad(8.0 * sin(t * 4.5)), 0.0)
			spine_rot = Vector3(deg_to_rad(-12.0), 0.0, 0.0)
			head_rot = Vector3(deg_to_rad(-10.0), deg_to_rad(12.0 * sin(t * 5.0)), deg_to_rad(10.0 * sin(t * 7.5)))
			l_arm = Vector3(deg_to_rad(-18.0), deg_to_rad(-84.0), deg_to_rad(6.0 - 18.0 * pump))
			r_arm = Vector3(deg_to_rad(-18.0), deg_to_rad(84.0), deg_to_rad(-6.0 + 18.0 * pump))
			l_fore = Vector3(0.0, deg_to_rad(-12.0), deg_to_rad(-6.0))
			r_fore = Vector3(0.0, deg_to_rad(12.0), deg_to_rad(6.0))

		EmoteId.BRAS_D_HONNEUR:
			var snap := smoothstep(0.14, 0.24, t)
			var bump := sin(maxf(0.0, t - 0.30) * 18.0) * smoothstep(0.30, 0.50, t)
			spine_rot = Vector3(deg_to_rad(-10.0 * snap), deg_to_rad(12.0 * snap), 0.0)
			head_rot = Vector3(deg_to_rad(-8.0 * snap), deg_to_rad(-10.0 * snap), 0.0)
			# Bras droit relevé à l'équerre (+95° au coude), bras gauche claque le creux du coude droit !
			r_arm = Vector3(deg_to_rad(-8.0), deg_to_rad(78.0), deg_to_rad(18.0 - 14.0 * bump))
			r_fore = Vector3(deg_to_rad(10.0), deg_to_rad(88.0 * snap), deg_to_rad(-86.0 * snap))
			l_arm = Vector3(deg_to_rad(16.0), deg_to_rad(-68.0), deg_to_rad(-34.0))
			l_fore = Vector3(0.0, deg_to_rad(-72.0 * snap), deg_to_rad(-14.0))

		EmoteId.TWERK_MACABRE:
			# Tourner les hanches face aux témoins (~155°), buste penché, secousses rapides du bassin & coup d'œil arrière !
			var shake := sin(t * 48.0)
			var sway_l := sin(t * 14.0)
			hips_off = Vector3(0.04 * scale_mult * sway_l, -0.17 * scale_mult + 0.045 * scale_mult * absf(shake), 0.0)
			hips_rot = Vector3(deg_to_rad(-18.0 + 22.0 * shake), deg_to_rad(155.0), deg_to_rad(14.0 * sway_l))
			spine_rot = Vector3(deg_to_rad(32.0 - 14.0 * shake), 0.0, 0.0)
			spine2_rot = Vector3(deg_to_rad(22.0), 0.0, 0.0)
			head_rot = Vector3(deg_to_rad(-28.0), deg_to_rad(-54.0), deg_to_rad(10.0 * sway_l))
			l_arm = Vector3(deg_to_rad(28.0), deg_to_rad(-44.0), deg_to_rad(-44.0))
			r_arm = Vector3(deg_to_rad(28.0), deg_to_rad(44.0), deg_to_rad(44.0))
			l_fore = Vector3(0.0, deg_to_rad(-32.0), 0.0)
			r_fore = Vector3(0.0, deg_to_rad(32.0), 0.0)
			l_uleg = Vector3(deg_to_rad(-36.0 + 10.0 * shake), 0.0, deg_to_rad(14.0))
			r_uleg = Vector3(deg_to_rad(-36.0 - 10.0 * shake), 0.0, deg_to_rad(-14.0))
			l_leg = Vector3(deg_to_rad(46.0), 0.0, 0.0)
			r_leg = Vector3(deg_to_rad(46.0), 0.0, 0.0)

		EmoteId.POULE_POSSEDEE:
			var flap := sin(t * 42.0)
			var crouch := absf(sin(t * 14.0))
			var peck := pow(maxf(0.0, sin(t * 20.0)), 2.0)
			hips_off = Vector3(0.0, -0.16 * scale_mult * crouch, 0.0)
			hips_rot = Vector3(0.0, deg_to_rad(16.0 * sin(t * 7.0)), 0.0)
			spine_rot = Vector3(deg_to_rad(22.0), 0.0, 0.0)
			head_rot = Vector3(deg_to_rad(36.0 * peck - 10.0), deg_to_rad(18.0 * sin(t * 8.0)), 0.0)
			l_arm = Vector3(0.0, deg_to_rad(-12.0), deg_to_rad(-28.0 + 38.0 * flap))
			r_arm = Vector3(0.0, deg_to_rad(12.0), deg_to_rad(28.0 - 38.0 * flap))
			l_fore = Vector3(0.0, deg_to_rad(-118.0), deg_to_rad(-28.0))
			r_fore = Vector3(0.0, deg_to_rad(118.0), deg_to_rad(28.0))
			l_uleg = Vector3(deg_to_rad(-32.0 * crouch), 0.0, deg_to_rad(12.0))
			r_uleg = Vector3(deg_to_rad(-32.0 * crouch), 0.0, deg_to_rad(-12.0))
			l_leg = Vector3(deg_to_rad(56.0 * crouch), 0.0, 0.0)
			r_leg = Vector3(deg_to_rad(56.0 * crouch), 0.0, 0.0)

		EmoteId.PIED_DE_NEZ:
			var sway := sin(t * 10.5)
			var tap := sin(t * 24.0)
			hips_off = Vector3(0.05 * scale_mult * sway, -0.04 * scale_mult * absf(sway), 0.0)
			hips_rot = Vector3(0.0, deg_to_rad(18.0 * sway), deg_to_rad(8.0 * sway))
			head_rot = Vector3(deg_to_rad(-8.0), deg_to_rad(-16.0 * sway), deg_to_rad(14.0 * sway))
			# Main gauche au bout du nez, main droite qui tape la fesse !
			l_arm = Vector3(deg_to_rad(-28.0), deg_to_rad(-64.0), deg_to_rad(-10.0))
			l_fore = Vector3(deg_to_rad(-10.0), deg_to_rad(-102.0), deg_to_rad(28.0))
			l_hand = Vector3(deg_to_rad(18.0 * tap), deg_to_rad(-14.0), 0.0)
			r_arm = Vector3(deg_to_rad(26.0), deg_to_rad(-24.0 + 18.0 * tap), deg_to_rad(52.0))
			r_fore = Vector3(0.0, deg_to_rad(44.0 + 24.0 * tap), 0.0)

		EmoteId.FAUSSE_AGONIE:
			var floor_y := 0.145 * scale_mult
			if t < 0.72:
				var k := smoothstep(0.0, 0.72, t)
				hips_off = Vector3(0.0, lerpf(0.0, floor_y - hips_stand_pos.y, k * k), 0.0)
				hips_rot = Vector3(deg_to_rad(-80.0 * k), deg_to_rad(14.0 * k), deg_to_rad(10.0 * k))
				spine_rot = Vector3(deg_to_rad(-16.0 * k), 0.0, 0.0)
				head_rot = Vector3(deg_to_rad(-22.0), 0.0, deg_to_rad(18.0 * k))
				l_arm = Vector3(deg_to_rad(-42.0), deg_to_rad(-52.0), deg_to_rad(24.0))
				l_fore = Vector3(0.0, deg_to_rad(-96.0), 0.0)
				r_arm = Vector3(deg_to_rad(-18.0), deg_to_rad(64.0), deg_to_rad(28.0))
				r_fore = Vector3(0.0, deg_to_rad(94.0), 0.0)
				l_uleg = Vector3(deg_to_rad(-36.0 * k), 0.0, deg_to_rad(12.0))
				r_uleg = Vector3(deg_to_rad(-28.0 * k), 0.0, deg_to_rad(-12.0))
			elif t < 2.40:
				var kick := sin((t - 0.72) * 14.0)
				var peek_up := smoothstep(1.60, 2.05, t)
				hips_off = Vector3(0.0, floor_y - hips_stand_pos.y, 0.0)
				hips_rot = Vector3(deg_to_rad(-80.0), deg_to_rad(14.0), deg_to_rad(10.0))
				spine_rot = Vector3(deg_to_rad(lerpf(-10.0, 24.0, peek_up)), 0.0, 0.0)
				head_rot = Vector3(deg_to_rad(lerpf(10.0, 42.0, peek_up)), deg_to_rad(18.0 * peek_up), 0.0)
				l_arm = Vector3(deg_to_rad(-28.0), deg_to_rad(-24.0), deg_to_rad(-22.0))
				r_arm = Vector3(deg_to_rad(-22.0), deg_to_rad(26.0), deg_to_rad(26.0))
				l_fore = Vector3(0.0, deg_to_rad(-38.0), 0.0)
				r_fore = Vector3(0.0, deg_to_rad(42.0), 0.0)
				# Jambes pointées vers le ciel (+Y grâce à Hips.x=-80°) pour pédaler sans toucher le sol !
				l_uleg = Vector3(deg_to_rad(-76.0 + 24.0 * kick), 0.0, deg_to_rad(10.0))
				r_uleg = Vector3(deg_to_rad(-76.0 - 24.0 * kick), 0.0, deg_to_rad(-10.0))
				l_leg = Vector3(deg_to_rad(42.0 - 18.0 * kick), 0.0, 0.0)
				r_leg = Vector3(deg_to_rad(42.0 + 18.0 * kick), 0.0, 0.0)
			else:
				var up := smoothstep(2.40, duration, t)
				hips_off = Vector3(0.0, lerpf(floor_y - hips_stand_pos.y, 0.0, up), 0.0)
				hips_rot = Vector3(deg_to_rad(lerpf(-80.0, 0.0, up)), deg_to_rad(lerpf(14.0, 0.0, up)), 0.0)
				l_uleg = Vector3(deg_to_rad(lerpf(-60.0, 0.0, up)), 0.0, 0.0)
				r_uleg = Vector3(deg_to_rad(lerpf(-60.0, 0.0, up)), 0.0, 0.0)
				l_leg = Vector3(deg_to_rad(lerpf(36.0, 0.0, up)), 0.0, 0.0)
				r_leg = Vector3(deg_to_rad(lerpf(36.0, 0.0, up)), 0.0, 0.0)

		EmoteId.DANSE_LOMBRIC:
			var w1 := sin(t * 8.5)
			var w2 := sin(t * 8.5 - 1.1)
			var crouch_w := absf(cos(t * 8.5))
			hips_off = Vector3(0.10 * scale_mult * w1, -0.11 * scale_mult * crouch_w, 0.0)
			hips_rot = Vector3(0.0, deg_to_rad(18.0 * w1), deg_to_rad(14.0 * w1))
			spine_rot = Vector3(deg_to_rad(8.0 * w2), 0.0, deg_to_rad(-18.0 * w2))
			spine2_rot = Vector3(deg_to_rad(10.0), 0.0, deg_to_rad(18.0 * w1))
			head_rot = Vector3(0.0, 0.0, deg_to_rad(-20.0 * w2))
			# Bras en l'air ondulant façon bonhomme gonflable
			l_arm = Vector3(0.0, deg_to_rad(-18.0 * w2), deg_to_rad(58.0 + 22.0 * w1))
			r_arm = Vector3(0.0, deg_to_rad(18.0 * w2), deg_to_rad(-58.0 + 22.0 * w1))
			l_fore = Vector3(0.0, deg_to_rad(-28.0 * w1), deg_to_rad(28.0 * w2))
			r_fore = Vector3(0.0, deg_to_rad(28.0 * w1), deg_to_rad(28.0 * w2))
			l_uleg = Vector3(deg_to_rad(-22.0 * crouch_w), 0.0, deg_to_rad(12.0))
			r_uleg = Vector3(deg_to_rad(-22.0 * crouch_w), 0.0, deg_to_rad(-12.0))
			l_leg = Vector3(deg_to_rad(42.0 * crouch_w), 0.0, 0.0)
			r_leg = Vector3(deg_to_rad(42.0 * crouch_w), 0.0, 0.0)

		EmoteId.CRACHAT_MEPRIS:
			if t < 0.72:
				var recoil := smoothstep(0.04, 0.24, t) * (1.0 - smoothstep(0.26, 0.42, t))
				var spit_fwd := smoothstep(0.25, 0.36, t) * exp(-maxf(0.0, t - 0.36) * 5.0)
				spine_rot = Vector3(deg_to_rad(-16.0 * recoil + 20.0 * spit_fwd), deg_to_rad(18.0 * spit_fwd), 0.0)
				head_rot = Vector3(deg_to_rad(-24.0 * recoil + 30.0 * spit_fwd), deg_to_rad(24.0 * spit_fwd), 0.0)
				r_arm = Vector3(deg_to_rad(4.0), deg_to_rad(-16.0), deg_to_rad(64.0))
				l_arm = Vector3(deg_to_rad(4.0), deg_to_rad(16.0), deg_to_rad(-64.0))
			else:
				# Époussetage dédaigneux des deux mains devant soi
				var brush := sin((t - 0.72) * 26.0)
				spine_rot = Vector3(deg_to_rad(6.0), deg_to_rad(-8.0), 0.0)
				head_rot = Vector3(deg_to_rad(8.0), deg_to_rad(-14.0), deg_to_rad(8.0))
				l_arm = Vector3(deg_to_rad(12.0), deg_to_rad(-62.0), deg_to_rad(-34.0))
				r_arm = Vector3(deg_to_rad(12.0), deg_to_rad(62.0), deg_to_rad(34.0))
				l_fore = Vector3(deg_to_rad(14.0 * brush), deg_to_rad(-68.0 + 18.0 * brush), 0.0)
				r_fore = Vector3(deg_to_rad(-14.0 * brush), deg_to_rad(68.0 - 18.0 * brush), 0.0)

	var hips_idx := skel.find_bone("Hips")
	if hips_idx != -1:
		skel.set_bone_pose_position(hips_idx, hips_stand_pos + hips_off * fade)
		_slerp_bone_euler(skel, hips_idx, hips_rot, fade)
	_slerp_bone_euler(skel, skel.find_bone("Spine"), spine_rot, fade)
	_slerp_bone_euler(skel, skel.find_bone("Spine2"), spine2_rot, fade)
	_slerp_bone_euler(skel, skel.find_bone("Head"), head_rot, fade)
	_slerp_bone_euler(skel, skel.find_bone("LeftArm"), l_arm, fade)
	_slerp_bone_euler(skel, skel.find_bone("RightArm"), r_arm, fade)
	_slerp_bone_euler(skel, skel.find_bone("LeftForeArm"), l_fore, fade)
	_slerp_bone_euler(skel, skel.find_bone("RightForeArm"), r_fore, fade)
	if l_hand != Vector3.ZERO:
		_slerp_bone_euler(skel, skel.find_bone("LeftHand"), l_hand, fade)
	if r_hand != Vector3.ZERO:
		_slerp_bone_euler(skel, skel.find_bone("RightHand"), r_hand, fade)
	if l_uleg != Vector3.ZERO:
		_slerp_bone_euler(skel, skel.find_bone("LeftUpLeg"), l_uleg, fade)
	if r_uleg != Vector3.ZERO:
		_slerp_bone_euler(skel, skel.find_bone("RightUpLeg"), r_uleg, fade)
	if l_leg != Vector3.ZERO:
		_slerp_bone_euler(skel, skel.find_bone("LeftLeg"), l_leg, fade)
	if r_leg != Vector3.ZERO:
		_slerp_bone_euler(skel, skel.find_bone("RightLeg"), r_leg, fade)

static func _slerp_bone_euler(skel: Skeleton3D, bi: int, euler: Vector3, w: float) -> void:
	if bi == -1 or w <= 0.001:
		return
	var cur := skel.get_bone_pose_rotation(bi)
	skel.set_bone_pose_rotation(bi, cur.slerp(Quaternion.from_euler(euler), clampf(w, 0.0, 1.0)))
