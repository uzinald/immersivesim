# 3D house

Press **F5** to launch [the house](../scenes/house.tscn). Walk with **WASD**, hold **Shift** to move faster, drag or use the arrow keys to look around, and scroll to zoom. **Tab** captures the pointer and **Esc** releases it. The kitchen is west of the living room. The laundry is through the kitchen. The east hall connects the bathroom, June's bedroom, your bedroom and the front door. Open it with **E** and walk through the covered porch into the fenced garden. Aim at a lower window pane and press **E** to raise or lower it.

Aim the center dot at an object within 1.55 m. The white outline and prompt show what **E** will do. Aim separately at appliance doors and controls. Stop a laundry cycle before opening its hatch. Step out of a swinging door's path to operate it. **E** or a movement key stands up after sitting.

Press **T** to cycle the length of a full day from **24 minutes** (default) to **5 minutes**, then **60 seconds** and back. The HUD shows the active day length. The house starts at 10:00. Sunrise is at 06:00 and sunset is at 18:00. The clock runs independently of movement and appliance timers.

[Cel ink](../life_sim/house_style.gdshader) applies outlines and stepped shading before the HUD. At sunset, the highlights turn amber and the shadows turn violet. [House](../life_sim/house.gd) updates the sun, sky, window lighting and sunset tint in `_update_daylight()`.

**H** shows the living-room study controls. **1-4** return to camera positions around June. **5-7** switch fixtures, **O** orbits the ceiling fixture, **C** toggles furniture collisions. Drag **June weight** from 0% (slim) to 100% (original) to [test the model](june_turn.md). Walls stay solid. For seated June's animation, weight and clothing controls, open [the 2D stage](../scenes/test_stage.tscn) and press **F6**.

**Space** jumps. Move toward a low surface as you jump to land on it. The jump clears about 70 cm with enough headroom. Aim at the water or brass side rail and press **E** to enter or leave the tub. The mixer, shower, drain at the foot of the tub and floating duck each have their own target. Water reacts to movement, supports the duck through buoyancy and rises as you step in.

## Moving and painting models

[House](../life_sim/house.gd) builds the scene at runtime. Inspect the Remote scene tree during play. [Rooms](../life_sim/rooms.gd) places furniture with one root per piece. [Garden](../life_sim/garden.gd) builds the yard, porch and roof. Coordinates are metres, Y is up and local +Z is forward. Edit a placement in the room function to move it permanently. Move the parent to carry child props, collision and interaction boxes with it. Hinged parts rotate about their hinge roots. [Living furniture](../life_sim/living_furniture.gd) provides the shared mesh and finish builders.

Edit the repeating strips in [art/house](../art/house/). A plaster tile covers 1.36 m by one storey, oak covers 2.6 x 0.65 m and a wet-room tile covers 31 cm square. Keep opposite edges aligned. Windows, pictures, rugs, trim and furnishings are separate geometry. Furniture uses the [material swatches](../life_sim/draft_art/living_materials.png) and selected cabinet and appliance details from [the detail sheet](../life_sim/draft_art/living_walls.png).

[Interaction](../life_sim/interaction.gd) casts from the camera each physics tick. The nearest solid can block the ray. Bind a local box to the movable model with the two action verbs and a callback that receives the requested state. Return false to reject a change. The selection camera isolates the model on render layer 20 and the [outline shader](../life_sim/focus.gdshader) expands the silhouette.

Furniture collision heights are measured from the local base of each piece. Use separate footprints for raised parts such as chair backs. Window offsets run along the wall’s local X axis from its midpoint. Each sash carries its own glass, rails and collision.

The street, neighbouring buildings and trees come from [City](../life_sim/city.gd), using the models in `art/3d/world/`.
