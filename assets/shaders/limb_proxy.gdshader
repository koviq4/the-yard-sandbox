shader_type spatial;

// THE INVISIBLE SHELL THAT MAKES HARD RULE 6 TRUE FOR A RAGDOLL LIMB.
//
// A grabbed or frozen prop shows its state because GripBeam hangs
// assets/materials/mat_prop_state.tres on the prop's MeshInstance3D as a
// `material_overlay`. A ragdoll has no such mesh per limb: the whole body is
// ONE skinned MeshInstance3D drawn from the Skeleton3D, so tinting it would
// tint the entire ragdoll rather than the arm you are holding, and doing
// nothing would mean a held limb shows no state at all. NOTES.md flagged
// exactly this as the ragdoll wave's job.
//
// So every PhysicalBone3D carries a small shell mesh sized to its own collision
// capsule, and THIS is that shell's base material: an additive pass that adds
// zero. It writes no depth, casts no shadow, changes not one pixel — until the
// beam drops mat_prop_state on top of it as an overlay, at which point the
// shell lights up in beam blue over that limb and nothing else. One shared
// resource for every limb of every ragdoll, exactly like the prop path.

render_mode unshaded, blend_add, depth_draw_never, shadows_disabled,
		fog_disabled, specular_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 1.0;
}
