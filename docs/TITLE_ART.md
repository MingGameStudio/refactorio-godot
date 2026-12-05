# Title logo

TitleLogo.png is an independent transparent title asset recreated/extracted from the user-provided Shadow at the Workshop Door.png prototype using the built-in ImageGen tool. The original is preserved. scenes/main/TitleScreen.tscn uses an AtlasTexture region to omit transparent padding; the English subtitle and all menu buttons remain separate native Godot nodes. The video remains TitleAnimation.ogv, so its resolution and moving composition differ from the still prototype.

Prompt: Extract the exact Chinese title lettering 无证制造 from upper left of this reference image into a standalone transparent PNG. Preserve the distinctive bold slanted angular industrial stencil letterforms, exact four characters 无证制造, warm ivory/off-white color, subtle scratches and distressed cracks, precise proportions and silhouette. Only those four Chinese characters, in one horizontal line. No English subtitle, no menu, no background, no shadows, no glow, no surrounding scene. Tight transparent canvas around the title, wide horizontal 4.6:1 lettering proportions. Faithfully isolate the supplied logo, do not redesign. Save local PNG asset.

## Welding audio

scenes/main/TitleScreen.tscn owns a WeldingAudio cue controller and two independent AudioStreamPlayers. Original video audio remains muted; WAV clips play at +3 dB. Cues (seconds -> clip index): 0 -> 0, 0.5833333 -> 1, 2.4166667 -> 0, 3.4583333 -> 1, 4.9166667 -> 0. They were aligned to the current 24 fps, approximately 5.17 second video's weld flashes, allowing for the slower attack of WeldingBuzz1. Adjust `cue_times`, `cue_sounds` and each player's volume in the inspector if the video changes.

The controller follows VideoStreamPlayer.stream_position instead of a separate timer. Loop completion stops tails and resets cue state. Pause follows the video; forward skips play only a still-relevant latest cue at the appropriate sample offset. Leaving the title scene stops the sounds. Run `tests/test_title_welding_audio.gd` to exercise cues, pause, seek and two actual video loops.
