# Prompts Google Flow & Lyria · Matemáticas (`mat-mult`)

Tema: **Introducción a la multiplicación** (Próximo paso · Introdución á multiplicación)

## 1. Referências de personagem (anexar no Google Flow)

- `godot-app/assets/mia/mia.webp` → `@Mia`
- `godot-app/assets/cat/gatuno.png` → `@Gatuno`

## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)

Salve cada clipe gerado em `tools/video-packs/mat-mult/clips/`:

1. **`clips/cena1.mp4`** — *Un atajo divertido*
   > `16:9 720p, 3D Pixar animated style, warm cozy magical study room, @Mia is a cheerful young girl smiling excitedly and pointing gently toward the air with sparkles of curiosity, @Gatuno is a cute orange tabby cat sitting beside her tilting his head playfully, soft golden sunlight, vibrant child-friendly colors, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`** — *Las cestas de manzanas*
   > `16:9 720p, 3D Pixar animated style, bright wooden table in a cozy kitchen, three woven baskets neatly arranged in a row, each basket holds four shiny red apples, @Mia counts the baskets happily while @Gatuno peeks curiously into one basket, warm lighting, smooth side tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`** — *Una tarta de números*
   > `16:9 720p, 3D Pixar animated style, charming whimsical kitchen counter, @Mia mixes colorful glowing fruit ingredients in a bowl and then opens a warm oven revealing a delicious golden apple pie with gentle steam, @Gatuno watches amazed wearing a tiny chef pose, cozy warm colors, soft medium shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** — *20 + 20 + 20 + 7 = 67*
   > `16:9 720p, 3D Pixar animated style, bright cheerful elementary classroom with colorful wooden desks and sunlit chalkboard, @Mia dances rhythmically while clapping to a fun school beat and @Gatuno bounces happily beside her on a desk with joyful musical sparkles in the air, vibrant warm colors, dynamic smooth camera pan, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`** — *Saltos de rana muy fáciles*
   > `16:9 720p, 3D Pixar animated style, sunny magical garden pond with green lily pads in a neat path, a cute friendly green frog hops rhythmically from pad to pad in joyful leaps while @Mia claps gently and @Gatuno watches the frog with big bright eyes, soft daylight, playful low-angle shot, no text, no letters, no numbers, no speech, soft ambient sound only`

6. **`clips/cena6.mp4`** — *¡Ya conoces el atajo!*
   > `16:9 720p, 3D Pixar animated style, warm cozy magical study room with soft golden sparkles in the air, @Mia gives a friendly encouraging wave and high-fives @Gatuno who purrs happily, joyful celebratory atmosphere, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Google Music / Lyria)

Opcionalmente salve em `tools/video-packs/mat-mult/musica/trilha_usuario.mp3` (ou `.wav`):

> `Cheerful, gentle, magical children's educational background music, soft acoustic piano, warm marimba, light pizzicato strings, calm playful tempo around 104 BPM, transitioning to an upbeat playful school beat at 116 BPM for the 67 song, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Gerar e publicar no perfil mobile

```powershell
python tools/produce_explore_video.py --build mat-mult
python tools/produce_explore_video.py --publish mat-mult --out-dir tools/video-packs/mat-mult/out
```
