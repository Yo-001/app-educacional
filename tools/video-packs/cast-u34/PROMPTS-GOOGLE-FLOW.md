# Prompts Google Flow & Lyria · Lingua Castelá (`cast-u34`)

Tema: **Diminutivos, compuestas y el nombre** (Unidades 3 y 4 · Diminutivos, compuestas y el nombre)

## 1. Referências de personagem (anexar no Google Flow)

- `godot-app/assets/mia/mia.webp` → `@Mia`
- `godot-app/assets/cat/gatuno.png` → `@Gatuno`

## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)

Salve cada clipe gerado em `tools/video-packs/cast-u34/clips/`:

1. **`clips/cena1.mp4`** — *Palabras curiosas sin prisa*
   > `16:9 720p, 3D Pixar animated style, magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles, @Mia waves cheerfully and introduces the topic with playful sparkles of curiosity while @Gatuno sits beside her tilting his head, vibrant child-friendly colors, soft warm lighting, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`** — *La varita mágica del tamaño*
   > `16:9 720p, 3D Pixar animated style, magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles, @Mia explores 'La varita mágica del tamaño' (perrito · perrazo) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`** — *Puzle de dos piezas*
   > `16:9 720p, 3D Pixar animated style, magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles, @Mia explores 'Puzle de dos piezas' (para + aguas = paraguas) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** — *Etiquetas para el mundo*
   > `16:9 720p, 3D Pixar animated style, magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles, @Mia explores 'Etiquetas para el mundo' (Mía, gato, colegio, lápiz) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`** — *Signos que dan un abrazo*
   > `16:9 720p, 3D Pixar animated style, magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles, @Mia explores 'Signos que dan un abrazo' (¿Jugamos? · ¡Qué bien!) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

6. **`clips/cena6.mp4`** — *Solo una primera visita*
   > `16:9 720p, 3D Pixar animated style, magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles, @Mia gives an encouraging smile and high-fives @Gatuno happily in a warm celebratory mood, vibrant child-friendly colors, soft warm lighting, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Google Music / Lyria)

Opcionalmente salve em `tools/video-packs/cast-u34/musica/trilha_usuario.mp3` (ou `.wav`):

> `Light, magical children's educational background music, bright acoustic piano, soft celesta, gentle strings, friendly curious tempo around 104 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Gerar e publicar no perfil mobile

```powershell
python tools/produce_explore_video.py --build cast-u34
python tools/produce_explore_video.py --publish cast-u34 --out-dir tools/video-packs/cast-u34/out
```
