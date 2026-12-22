# June in the house

Run [the house](../scenes/house.tscn) with **F5**. Press **H** to open the study controls and release the pointer. Drag **June weight** to change the model and **Outline** to adjust the line thickness from 0 to 20 mm (default 4 mm). **1-4** select the front, side, rear and three-quarter cameras. **5-7** switch lights and **O** orbits the ceiling light.

Choose **Jump** for quick repeated hops, **Jacks** for jumping jacks or **Walk** for an in-place stride. Press **Idle** to return to the hand-on-hip pose. The selected cycle keeps playing when you hide the controls. The study cameras leave extra room overhead for the jumps.

In idle, the palm follows the raised hip as June shifts her weight. After you pick a cushion, she steps back, bends forward, lowers her hips and settles against the backrest. She stretches one arm along the sofa toward the open seats and lets her other hand rest beside her hip. Standing up reverses the sequence. Choosing an exercise while seated queues it until she stands.

The sofa seat is 44 cm deep. The cushion picker and sit animation use `Furniture.SOFA_SEAT_Z` for the same landing point. When changing the sofa, check the shoulder blades and elbow against the back cushion and the shins against the front edge at light and heavy weights.

June follows the player within four metres when she has a clear view in front of her. Her eyes lead the turn, followed by her head, neck and shoulders. The [motion controller](../life_sim/june_motion.gd) solves the limbs on the [imported skeleton](../life_sim/june_rig.gd). Damped springs drive the body and sweater together. Hair tips use the same [movement](../life_sim/june_follow.gdshaderinc) in the colour and outline passes.

[June's scene](../scenes/june.tscn) wraps [the Blender export](../art/June.glb). The house scales her to about 1.6 m once at placement. Chest and belly use [spring physics](../life_sim/june_physics.gd): masks baked by the rig let the [shared shader](../life_sim/june_follow.gdshaderinc) move skin, clothing and ink together. The [skirt](../life_sim/june_skirt.gd) is generated at load: the exported skirt's outline at 0% weight, fitted tighter as weight rises, with the belly pushing the middle of the waist down while the sides stay on the hips. It wins the depth test over skin within 1.5 cm, so poses don't poke through. Skin has a warm shadow ramp, and the [cel shader](../life_sim/june_cel.gdshader) uses a procedural height field to round the belly and deepen the love handles and navel with weight. **Creases** in the L panel sets the relief strength. **Outline** controls the silhouette and the navel line. The love handles darken through lighting and occlusion alone. The chest uses only its mesh and imported normals. Look at June and press **E** to open the interaction wheel. Choose **Sit on couch**, aim at the closest of the three cushions and confirm with a click or **E**. **Esc** cancels. Use **Stand up** to return June to her standing spot. Choosing an exercise also returns her to standing. **Dress** opens the [wardrobe drawer](../ui/clothing_menu.gd) with a frontal full view; [june_wardrobe.gd](../life_sim/june_wardrobe.gd) lists only the 3D garments there. Close it with I, Esc or ✕. Garments are separate meshes listed in the [outfit table](../life_sim/june_outfit.gd); each follows the body and swings its loose part on its own spring. The study panel (H) tunes amplitude, elasticity, damping and softness; **Save for 0%** and **Save for 100%** write `life_sim/june_physics.json`, and weights in between blend the two. The [rig](../life_sim/june_rig.gd) also sizes the head to 121% and the hands to 75% by bone, and raises the exported knees by warping the leg mesh and moving the calf pivot. The [cel shader](../life_sim/june_cel.gdshader) inks a jawline fitted to the head mesh; its thickness follows the outline setting. Refit the knee constants and jaw points after replacing the model. The [weight script](../life_sim/june_weight.gd) sets `Thin` to `1 - weight`. At 0% (the default) June uses the Skyrim `_0` meshes. At 100% she uses the `_1` meshes. The body, hands, feet, sweater and skirt interpolate together.

The [source meshes](../art/3d/JuneSkyrim/meshes/) were imported with PyNifly in Blender 4.4. The sweater's extra body was removed. The head follows the body at the neck on both endpoints. The GLB embeds the converted textures, including the colour-matched face and tangent-space skin normals. Check the neckline and clothing hems at 0%, 25%, 50%, 75% and 100% after replacing the model.

[June's cel shader](../life_sim/june_cel.gdshader) lightens the skin and shades the model in bands under the house lights. The [outline shader](../life_sim/june_ink.gdshader) draws the silhouette from the same moving meshes. Doubling the camera distance halves the line width on screen at the same zoom. The eyes, brows, nose and mouth use their imported materials.

To add clothing, follow [june_clothing.md](june_clothing.md).

The left study panel has [body shape sliders](../life_sim/june_shape.gd): belly width and depth, torso width, hip width, love handles, thigh volume and calf volume. **Thigh volume** adds width above the knee and curves the front of the leg up into the underside of the belly. The rig uses the thin pose to distinguish thigh vertices from the overhang at high weights. The rig updates the surface normals with the shape so the outline follows the curve. **Calf volume** fades at the ankle. Values apply at 100% weight and scale from zero at 0%; **Save for 100%** writes `life_sim/june_shape.json`. The rig bakes each as a blend shape on the body and every garment from one position-based formula, leaving arms alone.

The debug setting lasts for the current house session. The seated 2D rig has its own weight controls.

**Belly depth** controls forward projection. **Upper belly** stretches the existing belly curve upward toward the chest, without pushing the chest forward. Its effect rises quickly through the first half of the slider.

## Fullness

Press **H**, then **Belly fullness**. The first slider previews 0–100% fullness at the current body weight. At zero, depth, normal tilt and tint all fade out. Depth and side growth change the silhouette. Width, height, centre and roundness shape the dome. Normal strength adjusts how it catches light. Hue, saturation and intensity control the skin tint.

**Centre height** moves the fullness dome and its upper falloff together, so it can reach the raised upper belly without moving the chest.

**Upper reach** uses the same upward curve as **Upper belly**, scaled by fullness and combined with the weight-driven shape. The two effects ease into the same maximum rather than stacking past it.

**Tint area** scales the width and height of the blush from 10% to 180%. At 100% it follows the fullness dome. **Intensity** sets the colour strength at the centre. Both save with the other fullness sliders.

Set **June weight** to 0%, preview at full capacity, tune the sliders and click **Save for 0%**. Repeat at 100% with **Save for 100%**. The buttons save the displayed settings to `life_sim/june_fullness.json`. Changing weight blends the saved settings and replaces unsaved edits. The preview amount stays independent of body weight and starts empty each session.

## Fabric and seating

While weight or body shape changes, the skirt uses its fitted mesh until the cloth worker returns the new drape. The simulation starts from the updated waist so the previous size doesn't cut through the belly.

The [skirt](../life_sim/june_cloth.gd) hangs from its waist as simulated particles that collide with outlines measured from the body. [june_belly.gd](../life_sim/june_belly.gd) solves how the belly rests on the thighs. The cropped sweater has its own damped movement against the skinned surface. These are collision approximations, so check the hem, sleeves and hands at the weight endpoints and intermediate settings after a fit change. The seated leg rig points the thighs forward and the shins down, with an orthogonal bend at each knee.
