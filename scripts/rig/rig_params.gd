class_name RigParams
extends Resource

@export_group("Breathing")
@export_range(8.0, 50.0, 0.1) var breath_rate_min := 14.0
@export_range(8.0, 50.0, 0.1) var breath_rate_max := 32.0
@export_range(0.0, 1.0, 0.01) var breath_depth_max := 1.0
@export_range(0.0, 1.0, 0.01) var breath_depth_min := 0.35
@export_range(0.0, 4.0, 0.05) var idle_breath_strength := 2.0
@export var breath_rate_curve: Curve
@export var breath_depth_curve: Curve

@export_group("Idle Shifts")
@export_range(0.0, 3.0, 0.05) var idle_shift_strength := 1.0
@export_range(0.0, 3.0, 0.05) var idle_head_tilt_degrees := 1.0
@export_range(0.0, 3.0, 0.05) var idle_arm_shift_degrees := 0.8
@export_range(0.0, 3.0, 0.05) var idle_leg_shift_degrees := 0.6
@export_range(0.0, 10.0, 0.1) var idle_sleeve_shift_per_degree := 3.0
@export_range(0.0, 5.0, 0.1) var idle_sleeve_breath_px := 1.5
@export_range(0.0, 5.0, 0.1) var idle_hand_drift_px := 1.2
@export_range(2.0, 60.0, 0.1) var idle_head_period := 11.3
@export_range(2.0, 60.0, 0.1) var idle_arm_r_period := 13.7
@export_range(2.0, 60.0, 0.1) var idle_arm_l_period := 17.9
@export_range(2.0, 60.0, 0.1) var idle_leg_r_period := 19.3
@export_range(2.0, 60.0, 0.1) var idle_leg_l_period := 23.9

@export_group("Digestion")
@export_range(0.0, 1.0, 0.01) var stomach_fullness := 0.0
# Body weight is normalized: 0.0 is stage 1 and 1.0 is the highest stage in STAGE_WEIGHTS_LBS.
# The UI works in pounds; use weight_lbs() / set_weight_lbs() to convert.
@export_range(0.0, 1.0, 0.01) var body_weight := 0.0
@export_range(0.0, 1.0, 0.01) var cheek_fullness := 0.0

const STAGE_PARTS := ["belly", "chest", "hips", "thighs"]
const STATIC_PARTS := ["torso", "cheeks", "head", "neck", "arms", "lower_legs"]
const EFFECTS := ["size", "slap_size", "squish", "bulge", "jiggle", "jiggle_damping", "drag", "elasticity"]
# Pounds at each drawn weight stage, lowest first. Append a weight when adding a stage; the
# weight slider spans the first to the last entry.
const STAGE_WEIGHTS_LBS := [142.0, 180.0, 220.0]

# Broad body-effects tuning. Belly, chest, hips and thighs blend between neighbouring stages
# (142, 180 and 220 lbs). Other parts keep one static set so weight does not change them.
@export_group("Belly Stage 1 (142 lbs)")
@export_range(0.0, 1.0, 0.01) var belly_size_stage_1 := 0.30
@export_range(0.0, 1.0, 0.01) var belly_slap_size_stage_1 := 0.65
@export_range(0.0, 1.0, 0.01) var belly_squish_stage_1 := 0.6
@export_range(0.0, 1.0, 0.01) var belly_bulge_stage_1 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_jiggle_stage_1 := 0.6
@export_range(0.0, 1.0, 0.01) var belly_jiggle_damping_stage_1 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_drag_stage_1 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_elasticity_stage_1 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_shadow_stage_1 := 0.6

@export_group("Belly Stage 2 (180 lbs)")
@export_range(0.0, 1.0, 0.01) var belly_size_stage_2 := 0.35
@export_range(0.0, 1.0, 0.01) var belly_slap_size_stage_2 := 0.70
@export_range(0.0, 1.0, 0.01) var belly_squish_stage_2 := 0.65
@export_range(0.0, 1.0, 0.01) var belly_bulge_stage_2 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_jiggle_stage_2 := 0.85
@export_range(0.0, 1.0, 0.01) var belly_jiggle_damping_stage_2 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_drag_stage_2 := 0.6
@export_range(0.0, 1.0, 0.01) var belly_elasticity_stage_2 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_shadow_stage_2 := 0.6

@export_group("Belly Stage 3 (220 lbs)")
@export_range(0.0, 1.0, 0.01) var belly_size_stage_3 := 0.4
@export_range(0.0, 1.0, 0.01) var belly_slap_size_stage_3 := 0.75
@export_range(0.0, 1.0, 0.01) var belly_squish_stage_3 := 0.7
@export_range(0.0, 1.0, 0.01) var belly_bulge_stage_3 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_jiggle_stage_3 := 1.0
@export_range(0.0, 1.0, 0.01) var belly_jiggle_damping_stage_3 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_drag_stage_3 := 0.7
@export_range(0.0, 1.0, 0.01) var belly_elasticity_stage_3 := 0.5
@export_range(0.0, 1.0, 0.01) var belly_shadow_stage_3 := 0.6

@export_group("Chest Stage 1 (142 lbs)")
@export_range(0.0, 1.0, 0.01) var chest_size_stage_1 := 0.30
@export_range(0.0, 1.0, 0.01) var chest_slap_size_stage_1 := 0.65
@export_range(0.0, 1.0, 0.01) var chest_squish_stage_1 := 0.48
@export_range(0.0, 1.0, 0.01) var chest_bulge_stage_1 := 0.40
@export_range(0.0, 1.0, 0.01) var chest_jiggle_stage_1 := 0.48
@export_range(0.0, 1.0, 0.01) var chest_jiggle_damping_stage_1 := 0.3
@export_range(0.0, 1.0, 0.01) var chest_drag_stage_1 := 0.40
@export_range(0.0, 1.0, 0.01) var chest_elasticity_stage_1 := 0.5

@export_group("Chest Stage 2 (180 lbs)")
@export_range(0.0, 1.0, 0.01) var chest_size_stage_2 := 0.35
@export_range(0.0, 1.0, 0.01) var chest_slap_size_stage_2 := 0.70
@export_range(0.0, 1.0, 0.01) var chest_squish_stage_2 := 0.52
@export_range(0.0, 1.0, 0.01) var chest_bulge_stage_2 := 0.40
@export_range(0.0, 1.0, 0.01) var chest_jiggle_stage_2 := 0.60
@export_range(0.0, 1.0, 0.01) var chest_jiggle_damping_stage_2 := 0.25
@export_range(0.0, 1.0, 0.01) var chest_drag_stage_2 := 0.40
@export_range(0.0, 1.0, 0.01) var chest_elasticity_stage_2 := 0.25

@export_group("Chest Stage 3 (220 lbs)")
@export_range(0.0, 1.0, 0.01) var chest_size_stage_3 := 0.4
@export_range(0.0, 1.0, 0.01) var chest_slap_size_stage_3 := 0.75
@export_range(0.0, 1.0, 0.01) var chest_squish_stage_3 := 0.56
@export_range(0.0, 1.0, 0.01) var chest_bulge_stage_3 := 0.4
@export_range(0.0, 1.0, 0.01) var chest_jiggle_stage_3 := 0.72
@export_range(0.0, 1.0, 0.01) var chest_jiggle_damping_stage_3 := 0.2
@export_range(0.0, 1.0, 0.01) var chest_drag_stage_3 := 0.4
@export_range(0.0, 1.0, 0.01) var chest_elasticity_stage_3 := 0.15

@export_group("Hips Stage 1 (142 lbs)")
@export_range(0.0, 1.0, 0.01) var hips_size_stage_1 := 0.30
@export_range(0.0, 1.0, 0.01) var hips_slap_size_stage_1 := 0.65
@export_range(0.0, 1.0, 0.01) var hips_squish_stage_1 := 0.30
@export_range(0.0, 1.0, 0.01) var hips_bulge_stage_1 := 0.25
@export_range(0.0, 1.0, 0.01) var hips_jiggle_stage_1 := 0.30
@export_range(0.0, 1.0, 0.01) var hips_jiggle_damping_stage_1 := 0.5
@export_range(0.0, 1.0, 0.01) var hips_drag_stage_1 := 0.25
@export_range(0.0, 1.0, 0.01) var hips_elasticity_stage_1 := 0.5

@export_group("Hips Stage 2 (180 lbs)")
@export_range(0.0, 1.0, 0.01) var hips_size_stage_2 := 0.35
@export_range(0.0, 1.0, 0.01) var hips_slap_size_stage_2 := 0.70
@export_range(0.0, 1.0, 0.01) var hips_squish_stage_2 := 0.325
@export_range(0.0, 1.0, 0.01) var hips_bulge_stage_2 := 0.25
@export_range(0.0, 1.0, 0.01) var hips_jiggle_stage_2 := 0.425
@export_range(0.0, 1.0, 0.01) var hips_jiggle_damping_stage_2 := 0.5
@export_range(0.0, 1.0, 0.01) var hips_drag_stage_2 := 0.30
@export_range(0.0, 1.0, 0.01) var hips_elasticity_stage_2 := 0.5

@export_group("Hips Stage 3 (220 lbs)")
@export_range(0.0, 1.0, 0.01) var hips_size_stage_3 := 0.4
@export_range(0.0, 1.0, 0.01) var hips_slap_size_stage_3 := 0.75
@export_range(0.0, 1.0, 0.01) var hips_squish_stage_3 := 0.35
@export_range(0.0, 1.0, 0.01) var hips_bulge_stage_3 := 0.25
@export_range(0.0, 1.0, 0.01) var hips_jiggle_stage_3 := 0.55
@export_range(0.0, 1.0, 0.01) var hips_jiggle_damping_stage_3 := 0.5
@export_range(0.0, 1.0, 0.01) var hips_drag_stage_3 := 0.35
@export_range(0.0, 1.0, 0.01) var hips_elasticity_stage_3 := 0.5

@export_group("Thighs Stage 1 (142 lbs)")
@export_range(0.0, 1.0, 0.01) var thighs_size_stage_1 := 0.30
@export_range(0.0, 1.0, 0.01) var thighs_slap_size_stage_1 := 0.65
@export_range(0.0, 1.0, 0.01) var thighs_squish_stage_1 := 0.42
@export_range(0.0, 1.0, 0.01) var thighs_bulge_stage_1 := 0.35
@export_range(0.0, 1.0, 0.01) var thighs_jiggle_stage_1 := 0.42
@export_range(0.0, 1.0, 0.01) var thighs_jiggle_damping_stage_1 := 0.5
@export_range(0.0, 1.0, 0.01) var thighs_drag_stage_1 := 0.35
@export_range(0.0, 1.0, 0.01) var thighs_elasticity_stage_1 := 0.5

@export_group("Thighs Stage 2 (180 lbs)")
@export_range(0.0, 1.0, 0.01) var thighs_size_stage_2 := 0.35
@export_range(0.0, 1.0, 0.01) var thighs_slap_size_stage_2 := 0.70
@export_range(0.0, 1.0, 0.01) var thighs_squish_stage_2 := 0.455
@export_range(0.0, 1.0, 0.01) var thighs_bulge_stage_2 := 0.35
@export_range(0.0, 1.0, 0.01) var thighs_jiggle_stage_2 := 0.595
@export_range(0.0, 1.0, 0.01) var thighs_jiggle_damping_stage_2 := 0.5
@export_range(0.0, 1.0, 0.01) var thighs_drag_stage_2 := 0.42
@export_range(0.0, 1.0, 0.01) var thighs_elasticity_stage_2 := 0.5

@export_group("Thighs Stage 3 (220 lbs)")
@export_range(0.0, 1.0, 0.01) var thighs_size_stage_3 := 0.4
@export_range(0.0, 1.0, 0.01) var thighs_slap_size_stage_3 := 0.75
@export_range(0.0, 1.0, 0.01) var thighs_squish_stage_3 := 0.49
@export_range(0.0, 1.0, 0.01) var thighs_bulge_stage_3 := 0.35
@export_range(0.0, 1.0, 0.01) var thighs_jiggle_stage_3 := 0.77
@export_range(0.0, 1.0, 0.01) var thighs_jiggle_damping_stage_3 := 0.5
@export_range(0.0, 1.0, 0.01) var thighs_drag_stage_3 := 0.49
@export_range(0.0, 1.0, 0.01) var thighs_elasticity_stage_3 := 0.5

@export_group("Other Parts (weight-independent)")
@export_range(0.0, 1.0, 0.01) var torso_size := 0.30
@export_range(0.0, 1.0, 0.01) var torso_slap_size := 0.65
@export_range(0.0, 1.0, 0.01) var torso_squish := 0.10
@export_range(0.0, 1.0, 0.01) var torso_bulge := 0.15
@export_range(0.0, 1.0, 0.01) var torso_jiggle := 0.05
@export_range(0.0, 1.0, 0.01) var torso_jiggle_damping := 0.8
@export_range(0.0, 1.0, 0.01) var torso_drag := 0.15
@export_range(0.0, 1.0, 0.01) var torso_elasticity := 0.05
@export_range(0.0, 1.0, 0.01) var cheeks_size := 0.30
@export_range(0.0, 1.0, 0.01) var cheeks_slap_size := 0.65
@export_range(0.0, 1.0, 0.01) var cheeks_squish := 0.12
@export_range(0.0, 1.0, 0.01) var cheeks_bulge := 0.10
@export_range(0.0, 1.0, 0.01) var cheeks_jiggle := 0.12
@export_range(0.0, 1.0, 0.01) var cheeks_jiggle_damping := 0.5
@export_range(0.0, 1.0, 0.01) var cheeks_drag := 0.10
@export_range(0.0, 1.0, 0.01) var cheeks_elasticity := 0.5
@export_range(0.0, 1.0, 0.01) var head_size := 0.30
@export_range(0.0, 1.0, 0.01) var head_slap_size := 0.65
@export_range(0.0, 1.0, 0.01) var head_squish := 0.03
@export_range(0.0, 1.0, 0.01) var head_bulge := 0.025
@export_range(0.0, 1.0, 0.01) var head_jiggle := 0.03
@export_range(0.0, 1.0, 0.01) var head_jiggle_damping := 0.5
@export_range(0.0, 1.0, 0.01) var head_drag := 0.025
@export_range(0.0, 1.0, 0.01) var head_elasticity := 0.5
@export_range(0.0, 1.0, 0.01) var neck_size := 0.30
@export_range(0.0, 1.0, 0.01) var neck_slap_size := 0.65
@export_range(0.0, 1.0, 0.01) var neck_squish := 0.03
@export_range(0.0, 1.0, 0.01) var neck_bulge := 0.025
@export_range(0.0, 1.0, 0.01) var neck_jiggle := 0.03
@export_range(0.0, 1.0, 0.01) var neck_jiggle_damping := 0.5
@export_range(0.0, 1.0, 0.01) var neck_drag := 0.025
@export_range(0.0, 1.0, 0.01) var neck_elasticity := 0.5
@export_range(0.0, 1.0, 0.01) var arms_size := 0.30
@export_range(0.0, 1.0, 0.01) var arms_slap_size := 0.65
@export_range(0.0, 1.0, 0.01) var arms_squish := 0.18
@export_range(0.0, 1.0, 0.01) var arms_bulge := 0.15
@export_range(0.0, 1.0, 0.01) var arms_jiggle := 0.18
@export_range(0.0, 1.0, 0.01) var arms_jiggle_damping := 0.5
@export_range(0.0, 1.0, 0.01) var arms_drag := 0.15
@export_range(0.0, 1.0, 0.01) var arms_elasticity := 0.5
@export_range(0.0, 1.0, 0.01) var lower_legs_size := 0.30
@export_range(0.0, 1.0, 0.01) var lower_legs_slap_size := 0.65
@export_range(0.0, 1.0, 0.01) var lower_legs_squish := 0.12
@export_range(0.0, 1.0, 0.01) var lower_legs_bulge := 0.10
@export_range(0.0, 1.0, 0.01) var lower_legs_jiggle := 0.12
@export_range(0.0, 1.0, 0.01) var lower_legs_jiggle_damping := 0.5
@export_range(0.0, 1.0, 0.01) var lower_legs_drag := 0.10
@export_range(0.0, 1.0, 0.01) var lower_legs_elasticity := 0.5


func stage_count() -> int:
	return STAGE_WEIGHTS_LBS.size()


# Stage is 1-based: stage 1 is the lightest drawn stage.
func stage_weight_lbs(stage: int) -> float:
	var index := clampi(stage - 1, 0, STAGE_WEIGHTS_LBS.size() - 1)
	return float(STAGE_WEIGHTS_LBS[index])


func min_weight_lbs() -> float:
	return float(STAGE_WEIGHTS_LBS[0])


func max_weight_lbs() -> float:
	return float(STAGE_WEIGHTS_LBS[STAGE_WEIGHTS_LBS.size() - 1])


# Interpolates between stage weights; 0.0 maps to stage 1 and 1.0 to the highest stage.
func weight_lbs() -> float:
	var last := STAGE_WEIGHTS_LBS.size() - 1
	if last <= 0:
		return min_weight_lbs()
	var stage_position := clampf(body_weight, 0.0, 1.0) * float(last)
	var index := mini(int(stage_position), last - 1)
	return lerpf(float(STAGE_WEIGHTS_LBS[index]), float(STAGE_WEIGHTS_LBS[index + 1]),
		stage_position - float(index))


func set_weight_lbs(value: float) -> void:
	var last := STAGE_WEIGHTS_LBS.size() - 1
	if last <= 0:
		body_weight = 0.0
		return
	var pounds := clampf(value, min_weight_lbs(), max_weight_lbs())
	for index in range(last):
		var low := float(STAGE_WEIGHTS_LBS[index])
		var high := float(STAGE_WEIGHTS_LBS[index + 1])
		if pounds <= high or index == last - 1:
			var fraction := inverse_lerp(low, high, pounds) if high > low else 0.0
			body_weight = clampf((float(index) + fraction) / float(last), 0.0, 1.0)
			return


# body_weight as a stage position: 0.0 is stage 1, 1.0 is stage 2, 2.0 is stage 3.
func stage_position() -> float:
	return clampf(body_weight, 0.0, 1.0) * float(stage_count() - 1)


# How far the morph from stage (step + 1) to stage (step + 2) has progressed, 0 to 1.
func step_progress(step: int) -> float:
	return clampf(stage_position() - float(step), 0.0, 1.0)


func part_effect(part: String, effect: String) -> float:
	if part in STAGE_PARTS:
		var position := stage_position()
		var index := mini(int(position), stage_count() - 2)
		return lerpf(float(get("%s_%s_stage_%d" % [part, effect, index + 1])),
			float(get("%s_%s_stage_%d" % [part, effect, index + 2])), position - float(index))
	return float(get("%s_%s" % [part, effect]))


func elasticity_speed(elasticity: float) -> float:
	return pow(1.6, (clampf(elasticity, 0.0, 1.0) - 0.5) * 2.0)


func elasticity_decay(elasticity: float) -> float:
	return 1.0 + (clampf(elasticity, 0.0, 1.0) - 0.5) * 0.8


func elasticity_range(elasticity: float) -> float:
	return 1.0 + (0.5 - clampf(elasticity, 0.0, 1.0)) * 0.8


func jiggle_damping_factor(damping: float) -> float:
	return pow(4.0, (clampf(damping, 0.0, 1.0) - 0.5) * 2.0)
