# HD-2D task acceptance UI

- `TaskOrderUI.tscn` is a reusable CanvasLayer. Its named, independent Control nodes, layout, shared font theme, button style resources and signal connections are authored directly in the scene, using the separate SVG assets in `assets/UI/TaskOrder/`; no reference screenshot is used at runtime.
- Edit `BatteryOrder.tres` in the inspector to change the exported properties from `TaskOrderData.gd`: ID, heading, title, quantity, description template, reward, icon and button labels. `{quantity}` is substituted in the description. UI scales uniformly with viewport size.
- XuZhixia3D owns the offer and the session-only acceptance state. `interacted` still fires on opening; `order_accepted(order)` fires once on acceptance. Acceptance does not award money or complete production; those belong to the future quest system. Acceptance is not persisted across game restarts yet.
- The existing player input owner forwards E / ui_cancel to the active modal. The modal has no global input callback. Movement is suppressed while open. Cancel leaves the offer and marker available; acceptance hides both marker and offer prompt. Buttons also support mouse clicks.
- Run `--headless --path . --script res://scenes/tests/test_xu_zhixia_interaction.gd` for the lifecycle tests; omit headless and add `-- --capture` for a screenshot in `scenes/tests/.runtime/task_order_preview.png`.

## Art provenance

Panel.svg, Accept.svg, Cancel.svg, Stripes.svg and Indicator.svg are editable vector reconstructions of the supplied prototype. BatteryCrate.png is a transparent standalone recreation/extraction generated with the built-in ImageGen tool from the supplied prototype (not a full screenshot crop). Original PNGs and the reference screenshot are unchanged.

ImageGen prompt: Extract ONLY the small industrial battery shipping crate icon shown left of 'Battery Packs' in the reference UI. Faithfully recreate that exact isometric gray steel crate, dark ribbed lid with handle, yellow/black hazard stripes on front, small mint green back latch, chunky game sprite shading. Standalone reusable game inventory icon centered tightly in a square transparent canvas, entire crate visible, almost fills canvas with 4% padding. True transparent background. No UI, no panel, no typography, no scenery, no floor, no extra objects. Output PNG asset and provide local saved file path.

## Order progress HUD

`TaskOrderHUD.tscn` is a standalone CanvasLayer with the frame, icon, indicator, stripes, labels, three empty progress cells and font theme authored directly in the scene. Open it in Godot to preview/edit the default 0/3 layout; it hides itself only when the game starts. The HD-2D test scene connects XuZhixia3D.order_accepted to its set_order method. Existing debug instructions are placed at the bottom to leave the HUD clear.

- `set_order(data)` binds the order, resets progress to zero and shows the HUD.
- `set_progress(completed_count)` updates the count and filled cells, clamped to the order quantity.
- `refresh_order()` refreshes changed data, adjusting the number of cells. Additional cells duplicate the scene-authored template; the default three are never built in code.
- `clear_order()` hides the HUD and clears its order.

The HUD is presentation only: production events, rewards and persistence are not wired yet. The reference's 2/5 is a visual test state; accepting the actual order starts at 0/3. Test capture outputs are `scenes/tests/.runtime/task_order_hud_0.png` and `task_order_hud_2.png`.

Art reuse: BatteryCrate.png, Indicator.svg and Stripes.svg come from the existing task-acceptance UI. HUDPanel.svg adapts the existing editable metallic frame to the reference's compact shape; ProgressEmpty.svg and ProgressFilled.svg independently reconstruct its progress cells. No full screenshot is used by the HUD.

The current battery order requirement is configured once as `quantity = 3` in `BatteryOrder.tres`. Both UI scenes contain matching editor preview placeholders only; runtime descriptions, cell counts and progress limits read the accepted order resource, never those placeholders. Other orders may override the generic resource default independently.
