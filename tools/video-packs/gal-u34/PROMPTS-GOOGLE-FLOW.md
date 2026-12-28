# Prompts Google Flow & Lyria · Lingua Galega (`gal-u34`)

Tema: **Sílabas, o nome e signos** (Unidades 3 e 4 · Sílabas, o nome e signos)

## 1. Referências de personagem (anexar no Google Flow)

- `godot-app/assets/mia/mia.webp` → `@Mia`
- `godot-app/assets/cat/gatuno.png` → `@Gatuno`

## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)

Salve cada clipe gerado em `tools/video-packs/gal-u34/clips/`:

1. **`clips/cena1.mp4`** — *Xogamos devagar coas palabras*
   > `16:9 720p, 3D Pixar animated style, warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes, @Mia waves cheerfully and introduces the topic with playful sparkles of curiosity while @Gatuno sits beside her tilting his head, vibrant child-friendly colors, soft warm lighting, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`** — *Sílabas, palmas musicais*
   > `16:9 720p, 3D Pixar animated style, warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes, @Mia explores 'Sílabas, palmas musicais' (ga-tu-no: 3 palmas!) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`** — *Dous disfraces: C e QU*
   > `16:9 720p, 3D Pixar animated style, warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes, @Mia explores 'Dous disfraces: C e QU' (casa (C) · queixo (QU)) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** — *Etiquetas dos xoguetes*
   > `16:9 720p, 3D Pixar animated style, warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes, @Mia explores 'Etiquetas dos xoguetes' (Etiquetas: Gatuno, mochila) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`** — *Signos cheos de emoción*
   > `16:9 720p, 3D Pixar animated style, warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes, @Mia explores 'Signos cheos de emoción' (? curiosidade · ! alegría) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

6. **`clips/cena6.mp4`** — *Xa demos a primeira volta*
   > `16:9 720p, 3D Pixar animated style, warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes, @Mia gives an encouraging smile and high-fives @Gatuno happily in a warm celebratory mood, vibrant child-friendly colors, soft warm lighting, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Google Music / Lyria)

Opcionalmente salve em `tools/video-packs/gal-u34/musica/trilha_usuario.mp3` (ou `.wav`):

> `Playful, warm children's educational background music, soft pizzicato strings, acoustic piano, light woodblock rhythm, cheerful tempo around 104 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Gerar e publicar no perfil mobile

```powershell
python tools/produce_explore_video.py --build gal-u34
python tools/produce_explore_video.py --publish gal-u34 --out-dir tools/video-packs/gal-u34/out
```
