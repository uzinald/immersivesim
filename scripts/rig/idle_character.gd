extends Node2D

@export var params: RigParams = RigParams.new()

enum AnimationMode { STILL, BREATHING, BOUNCING }

const INHALE_FRACTION := 0.42
const MOTION_RANGE_MULTIPLIER := 2.0
const BOUNCE_CYCLE := 5.2
const BOUNCE_JIGGLE_REFERENCE := 0.6
const CharacterShading := preload("res://scripts/rig/character_shading.gd")
const CharacterInteraction := preload("res://scripts/rig/character_interaction.gd")
const ClothingManager := preload("res://scripts/rig/clothing_manager.gd")

@onready var hips_fx: Bone2D = %hips_fx
@onready var chest_fx: Bone2D = %spine_chest_fx
@onready var chest_r_fx: Bone2D = %chest_R_fx
@onready var chest_l_fx: Bone2D = %chest_L_fx
@onready var belly_fx: Bone2D = %belly_root_fx
@onready var neck_fx: Bone2D = %neck_fx
@onready var head_fx: Bone2D = %head_fx
@onready var shoulder_r_fx: Bone2D = %shoulder_R_fx
@onready var shoulder_l_fx: Bone2D = %shoulder_L_fx
@onready var arm_r_fx: Bone2D = %arm_R_upper_fx
@onready var arm_l_fx: Bone2D = %arm_L_upper_fx
@onready var elbow_r_fx: Bone2D = %elbow_R_fx
@onready var elbow_l_fx: Bone2D = %elbow_L_fx
@onready var wrist_r_fx: Bone2D = %wrist_R_fx
@onready var wrist_l_fx: Bone2D = %wrist_L_fx
@onready var hip_r_fx: Bone2D = %hip_R_fx
@onready var hip_l_fx: Bone2D = %hip_L_fx
@onready var thigh_r_fx: Bone2D = %thigh_R_fx
@onready var thigh_l_fx: Bone2D = %thigh_L_fx
@onready var knee_r_fx: Bone2D = %knee_R_fx
@onready var knee_l_fx: Bone2D = %knee_L_fx
@onready var ankle_r_fx: Bone2D = %ankle_R_fx
@onready var ankle_l_fx: Bone2D = %ankle_L_fx
@onready var hair_back_r_fx: Bone2D = %hair_back_R1_fx
@onready var hair_back_l_fx: Bone2D = %hair_back_L1_fx
@onready var hair_side_r_fx: Bone2D = %hair_side_R1_fx
@onready var hair_side_l_fx: Bone2D = %hair_side_L1_fx
@onready var hair_side_r_tip_fx: Bone2D = %hair_side_R2_fx
@onready var hair_side_l_tip_fx: Bone2D = %hair_side_L2_fx
@onready var bangs_fx: Bone2D = %bangs1_fx
@onready var ahoge_fx: Bone2D = %ahoge1_fx

var _breath_phase := 0.0
var _head_phase := 0.13
var _arm_r_phase := 0.27
var _arm_l_phase := 0.56
var _leg_r_phase := 0.39
var _leg_l_phase := 0.75
var _wrist_r_anchor: Vector2
var _wrist_l_anchor: Vector2
var _wrist_r_angle: float
var _wrist_l_angle: float
var _ankle_r_anchor: Vector2
var _ankle_l_anchor: Vector2
var _ankle_r_angle: float
var _ankle_l_angle: float
var animation_mode := AnimationMode.BREATHING
var _animation_paused := false
var _bounce_time := 0.0
var _arm_reach_warned := false
var _arm_geometry_warned := false
var _shading: CharacterShading
var _interaction: CharacterInteraction
var _clothing: Node


func _ready() -> void:
	params = params.duplicate(true)
	_shading = CharacterShading.new(self)
	_interaction = CharacterInteraction.new(self, params)
	var positions := _interaction.enable_art_transition(_shading.enable_art_transition(),
		_shading.second_step_landmarks())
	_shading.set_art_positions(positions)
	_wrist_r_anchor = to_local(wrist_r_fx.global_position)
	_wrist_l_anchor = to_local(wrist_l_fx.global_position)
	_wrist_r_angle = (global_transform.affine_inverse() * wrist_r_fx.global_transform).get_rotation()
	_wrist_l_angle = (global_transform.affine_inverse() * wrist_l_fx.global_transform).get_rotation()
	_ankle_r_anchor = to_local(ankle_r_fx.global_position)
	_ankle_l_anchor = to_local(ankle_l_fx.global_position)
	_ankle_r_angle = (global_transform.affine_inverse() * ankle_r_fx.global_transform).get_rotation()
	_ankle_l_angle = (global_transform.affine_inverse() * ankle_l_fx.global_transform).get_rotation()
	_clothing = ClothingManager.new()
	_clothing.name = "ClothingManager"
	add_child(_clothing)
	_clothing.setup(self, _shading, _interaction, params)


func get_clothing() -> Node:
	return _clothing


func _process(delta: float) -> void:
	var animate := not _animation_paused and animation_mode != AnimationMode.STILL
	var animation_delta := delta if animate else 0.0
	var breathing_strength := params.idle_breath_strength if animate else 0.0
	var idle_strength := params.idle_shift_strength if animate else 0.0
	var bouncing := animate and animation_mode == AnimationMode.BOUNCING
	if bouncing:
		_bounce_time = fposmod(_bounce_time + animation_delta, BOUNCE_CYCLE)
	var lift := _bounce_lift(_bounce_time) if bouncing else 0.0
	var hair_sway := _bounce_jiggle(maxf(0.0, _bounce_time - 0.045)) if bouncing else 0.0
	var lock_sway := _hair_flow(maxf(0.0, _bounce_time - 0.025)) if bouncing else 0.0
	var lock_tip_sway := _hair_flow(maxf(0.0, _bounce_time - 0.11)) if bouncing else 0.0
	var belly_jiggle := _bounce_part_wave("belly", "jiggle") if bouncing else 0.0
	var belly_squish := _bounce_part_wave("belly", "squish") if bouncing else 0.0
	var chest_jiggle := _bounce_part_wave("chest", "jiggle", 0.035) if bouncing else 0.0
	var chest_squish := _bounce_part_wave("chest", "squish", 0.035) if bouncing else 0.0
	var hips_jiggle := _bounce_part_wave("hips", "jiggle") if bouncing else 0.0
	var torso_jiggle := _bounce_part_wave("torso", "jiggle", 0.035) if bouncing else 0.0
	var shoulder_jiggle := _bounce_part_wave("arms", "jiggle", 0.035) if bouncing else 0.0
	var neck_jiggle := _bounce_part_wave("neck", "jiggle", 0.035) if bouncing else 0.0
	var head_jiggle := _bounce_part_wave("head", "jiggle", 0.035) if bouncing else 0.0
	var head_hair_jiggle := _bounce_part_wave("head", "jiggle", 0.045) if bouncing else 0.0
	var thigh_jiggle := _bounce_part_wave("thighs", "jiggle") if bouncing else 0.0
	var thigh_squish := _bounce_part_wave("thighs", "squish") if bouncing else 0.0
	var fullness := clampf(params.stomach_fullness, 0.0, 1.0)
	var rate_blend := fullness
	var depth_blend := fullness
	if params.breath_rate_curve != null:
		rate_blend = clampf(params.breath_rate_curve.sample_baked(fullness), 0.0, 1.0)
	if params.breath_depth_curve != null:
		depth_blend = clampf(params.breath_depth_curve.sample_baked(fullness), 0.0, 1.0)
	var rate := lerpf(params.breath_rate_min, params.breath_rate_max, rate_blend)
	var depth := lerpf(params.breath_depth_max, params.breath_depth_min, depth_blend) * breathing_strength
	_breath_phase = fposmod(_breath_phase + rate * animation_delta / 60.0, 1.0)
	var breath := _breath_at(_breath_phase) * depth
	var delayed := _breath_at(fposmod(_breath_phase - 0.03, 1.0)) * depth
	var breath_motion := breath * MOTION_RANGE_MULTIPLIER
	var delayed_motion := delayed * MOTION_RANGE_MULTIPLIER

	_head_phase = fposmod(_head_phase + animation_delta / params.idle_head_period, 1.0)
	_arm_r_phase = fposmod(_arm_r_phase + animation_delta / params.idle_arm_r_period, 1.0)
	_arm_l_phase = fposmod(_arm_l_phase + animation_delta / params.idle_arm_l_period, 1.0)
	_leg_r_phase = fposmod(_leg_r_phase + animation_delta / params.idle_leg_r_period, 1.0)
	_leg_l_phase = fposmod(_leg_l_phase + animation_delta / params.idle_leg_l_period, 1.0)
	var shift_strength := idle_strength * MOTION_RANGE_MULTIPLIER
	var head_shift := sin(TAU * _head_phase) * params.idle_head_tilt_degrees * shift_strength
	var arm_r_shift := sin(TAU * _arm_r_phase) * params.idle_arm_shift_degrees * shift_strength
	var arm_l_shift := sin(TAU * _arm_l_phase) * params.idle_arm_shift_degrees * shift_strength
	var leg_r_shift := sin(TAU * _leg_r_phase) * params.idle_leg_shift_degrees * shift_strength
	var leg_l_shift := sin(TAU * _leg_l_phase) * params.idle_leg_shift_degrees * shift_strength

	hips_fx.position = hips_fx.rest.origin + Vector2(0.0, 0.45 * breath_motion - lift + 8.0 * hips_jiggle)
	chest_fx.position = chest_fx.rest.origin + Vector2(0.0, -3.2 * breath_motion + 5.0 * torso_jiggle)
	chest_fx.rotation = deg_to_rad(0.08 * breath_motion + 0.5 * torso_jiggle)
	chest_r_fx.position = chest_r_fx.rest.origin + Vector2(-3.5, -0.8) * breath_motion + Vector2(-9.0, 50.0) * chest_jiggle
	chest_l_fx.position = chest_l_fx.rest.origin + Vector2(3.5, -0.8) * breath_motion + Vector2(9.0, 50.0) * chest_jiggle
	chest_r_fx.scale = Vector2.ONE + Vector2(0.03, 0.018) * breath + Vector2(-0.06, 0.14) * chest_squish
	chest_l_fx.scale = Vector2.ONE + Vector2(0.03, 0.018) * breath + Vector2(-0.06, 0.14) * chest_squish
	belly_fx.position = belly_fx.rest.origin + Vector2(0.0, 0.8 * delayed_motion + 17.0 * belly_jiggle)
	belly_fx.scale = Vector2.ONE + Vector2(0.006, 0.004) * delayed + Vector2(-0.025, 0.03) * belly_squish
	var sleeve_r := params.idle_sleeve_breath_px * breath_motion + params.idle_sleeve_shift_per_degree * arm_r_shift
	var sleeve_l := params.idle_sleeve_breath_px * delayed_motion + params.idle_sleeve_shift_per_degree * arm_l_shift
	shoulder_r_fx.position = shoulder_r_fx.rest.origin + Vector2(-sleeve_r, -1.3 * breath_motion + 0.55 * lift - 5.0 * shoulder_jiggle)
	shoulder_l_fx.position = shoulder_l_fx.rest.origin + Vector2(sleeve_l, -1.2 * delayed_motion + 0.55 * lift - 5.0 * shoulder_jiggle)
	neck_fx.rotation = deg_to_rad(-0.08 * breath_motion + 0.07 * head_shift - 0.5 * neck_jiggle)
	head_fx.rotation = deg_to_rad(0.06 * delayed_motion + 0.2 * head_shift + 0.35 * head_jiggle)
	neck_fx.position = neck_fx.rest.origin + Vector2(0.0, 1.5 * neck_jiggle)
	head_fx.position = head_fx.rest.origin + Vector2(0.0, 3.0 * head_hair_jiggle)
	var hand_r_drift := Vector2(1.0, 0.35) * sin(TAU * _arm_r_phase) * params.idle_hand_drift_px * idle_strength
	var hand_l_drift := Vector2(1.0, 0.35) * sin(TAU * _arm_l_phase) * params.idle_hand_drift_px * idle_strength
	var push := lift / 72.0
	var wrist_flex := deg_to_rad(12.0) * push
	var fingertip_r := Vector2(650.0, 2180.0)
	var fingertip_l := Vector2(1950.0, 2180.0)
	var wrist_r_target := fingertip_r + (_wrist_r_anchor - fingertip_r).rotated(-wrist_flex)
	var wrist_l_target := fingertip_l + (_wrist_l_anchor - fingertip_l).rotated(wrist_flex)
	_solve_arm(arm_r_fx, elbow_r_fx, wrist_r_fx, wrist_r_target + hand_r_drift, _wrist_r_angle - wrist_flex)
	_solve_arm(arm_l_fx, elbow_l_fx, wrist_l_fx, wrist_l_target + hand_l_drift, _wrist_l_angle + wrist_flex)
	hip_r_fx.position = hip_r_fx.rest.origin + Vector2(0.0, 0.85 * lift)
	hip_l_fx.position = hip_l_fx.rest.origin + Vector2(0.0, 0.85 * lift)
	thigh_r_fx.position = thigh_r_fx.rest.origin + Vector2(0.0, 16.0 * thigh_jiggle)
	thigh_l_fx.position = thigh_l_fx.rest.origin + Vector2(0.0, 16.0 * thigh_jiggle)
	thigh_r_fx.scale = Vector2.ONE + Vector2(0.045, -0.025) * thigh_squish
	thigh_l_fx.scale = Vector2.ONE + Vector2(0.045, -0.025) * thigh_squish
	if bouncing:
		_solve_arm(hip_r_fx, knee_r_fx, ankle_r_fx, _ankle_r_anchor, _ankle_r_angle)
		_solve_arm(hip_l_fx, knee_l_fx, ankle_l_fx, _ankle_l_anchor, _ankle_l_angle)
	else:
		_set_limb_shift(hip_r_fx, knee_r_fx, ankle_r_fx, leg_r_shift)
		_set_limb_shift(hip_l_fx, knee_l_fx, ankle_l_fx, leg_l_shift)
	hair_back_r_fx.rotation = deg_to_rad(-0.1 * delayed_motion - 12.0 * hair_sway)
	hair_back_l_fx.rotation = deg_to_rad(0.1 * delayed_motion + 12.0 * hair_sway)
	hair_side_r_fx.rotation = deg_to_rad(-0.08 * delayed_motion - 4.0 * lock_sway)
	hair_side_l_fx.rotation = deg_to_rad(0.08 * delayed_motion + 4.0 * lock_sway)
	hair_side_r_tip_fx.rotation = deg_to_rad(-12.0 * lock_tip_sway)
	hair_side_l_tip_fx.rotation = deg_to_rad(12.0 * lock_tip_sway)
	bangs_fx.rotation = deg_to_rad(0.04 * delayed_motion + 16.0 * hair_sway)
	ahoge_fx.rotation = deg_to_rad(-0.12 * delayed_motion - 30.0 * hair_sway)
	ahoge_fx.position = ahoge_fx.rest.origin + Vector2(0.0, 18.0 * hair_sway)
	_shading.update_casts(bangs_fx.rotation, hair_side_r_fx.rotation, hair_side_l_fx.rotation, neck_fx.rotation + head_fx.rotation)
	_shading.apply_touch_look(params)
	_interaction.update(delta)
	_shading.update_art_transition(params.stage_position())


func set_animation_mode(mode: int) -> void:
	if mode < AnimationMode.STILL or mode > AnimationMode.BOUNCING:
		push_error("Unknown character animation mode: " + str(mode))
		return
	animation_mode = mode
	_bounce_time = 0.0
	if is_node_ready():
		_process(0.0)


func set_animation_paused(value: bool) -> void:
	_animation_paused = value


func _bounce_lift(time: float) -> float:
	if time < 0.18:
		return 72.0 * sin(PI * 0.5 * time / 0.18)
	if time < 0.44:
		return 72.0 * cos(PI * 0.5 * (time - 0.18) / 0.26)
	if time < 0.75:
		return 28.0 * sin(PI * (time - 0.44) / 0.31)
	if time < 0.96:
		return 11.0 * sin(PI * (time - 0.75) / 0.21)
	return 0.0


func _bounce_jiggle(time: float, speed: float = 1.0, decay: float = 1.0) -> float:
	var result := 0.0
	for impact in [[0.18, 0.45], [0.44, 1.0], [0.75, 0.45], [0.96, 0.2]]:
		var elapsed: float = time - impact[0]
		if elapsed >= 0.0:
			result += float(impact[1]) * exp(-5.2 * decay * elapsed) * sin(TAU * 4.2 * speed * elapsed)
	return result


func _bounce_part_wave(part: String, effect: String, delay: float = 0.0) -> float:
	var elasticity := params.part_effect(part, "elasticity")
	var damping := params.jiggle_damping_factor(params.part_effect(part, "jiggle_damping"))
	var amplitude := params.part_effect(part, effect) / BOUNCE_JIGGLE_REFERENCE
	var wave := _bounce_jiggle(maxf(0.0, _bounce_time - delay),
		params.elasticity_speed(elasticity), params.elasticity_decay(elasticity) * damping)
	return wave * amplitude * params.elasticity_range(elasticity)


func _hair_flow(time: float) -> float:
	var result := 0.0
	for impact in [[0.18, 0.45], [0.44, 1.0], [0.75, 0.45], [0.96, 0.2]]:
		var elapsed: float = time - impact[0]
		if elapsed >= 0.0:
			result += float(impact[1]) * exp(-2.8 * elapsed) * sin(TAU * 2.0 * elapsed)
	return result


func set_surface_pressure(part: String, uv: Vector2, radius: float, depth: float, drag: Vector2 = Vector2.ZERO) -> bool:
	if _shading == null:
		push_error("Character shading is not initialized yet.")
		return false
	return _shading.set_pressure(part, uv, radius, depth, drag)


func begin_surface_interaction(position: Vector2) -> bool:
	return _interaction.begin(position)


func move_surface_interaction(position: Vector2) -> void:
	_interaction.move(position)


func end_surface_interaction() -> void:
	_interaction.end()


func replace_surface_art(part: String, texture: Texture2D) -> bool:
	if _interaction == null or _shading == null:
		push_error("Character interaction is not initialized yet.")
		return false
	if not _interaction.replace_art(part, texture):
		return false
	_shading.refresh_caster(part)
	return true


func _set_limb_shift(upper: Bone2D, middle: Bone2D, end: Bone2D, degrees: float) -> void:
	upper.rotation = deg_to_rad(degrees)
	middle.rotation = deg_to_rad(-0.45 * degrees)
	end.rotation = deg_to_rad(-0.55 * degrees)


func _solve_arm(upper: Bone2D, elbow: Bone2D, wrist: Bone2D, target: Vector2, hand_angle: float) -> void:
	upper.rotation = upper.rest.get_rotation()
	elbow.rotation = elbow.rest.get_rotation()
	wrist.rotation = wrist.rest.get_rotation()
	var shoulder_pos := to_local(upper.global_position)
	var elbow_pos := to_local(elbow.global_position)
	var wrist_pos := to_local(wrist.global_position)
	var upper_vector := elbow_pos - shoulder_pos
	var lower_vector := wrist_pos - elbow_pos
	var upper_length := upper_vector.length()
	var lower_length := lower_vector.length()
	var target_vector := target - shoulder_pos
	var bend := signf(upper_vector.cross(lower_vector))
	if upper_length < 0.01 or lower_length < 0.01 or target_vector.length() < 0.01 or bend == 0.0:
		if not _arm_geometry_warned:
			push_error("Cannot solve a limb with degenerate bone positions.")
			_arm_geometry_warned = true
		return
	var target_distance := target_vector.length()
	var distance := clampf(target_distance, absf(upper_length - lower_length) + 0.01, upper_length + lower_length - 0.01)
	if not is_equal_approx(distance, target_distance) and not _arm_reach_warned:
		push_warning("An idle limb target is outside its reach.")
		_arm_reach_warned = true
	var reachable_target := shoulder_pos + target_vector.normalized() * distance
	var cosine := clampf((upper_length * upper_length + distance * distance - lower_length * lower_length) / (2.0 * upper_length * distance), -1.0, 1.0)
	var upper_angle := target_vector.angle() - bend * acos(cosine)
	upper.rotation += angle_difference(upper_vector.angle(), upper_angle)
	elbow_pos = to_local(elbow.global_position)
	wrist_pos = to_local(wrist.global_position)
	elbow.rotation += angle_difference((wrist_pos - elbow_pos).angle(), (reachable_target - elbow_pos).angle())
	var current_hand_angle := (global_transform.affine_inverse() * wrist.global_transform).get_rotation()
	wrist.rotation += angle_difference(current_hand_angle, hand_angle)


func _breath_at(phase: float) -> float:
	if phase < INHALE_FRACTION:
		return smoothstep(0.0, INHALE_FRACTION, phase)
	return 1.0 - smoothstep(INHALE_FRACTION, 1.0, phase)
