# Prompts Google Flow & Lyria · Ciencias Sociais (`soc-s3`)

Tema: **Coñecer o noso contorno** (Situación 3 · Coñecer o noso contorno)

## 1. Referências de personagem (anexar no Google Flow)

- `godot-app/assets/mia/mia.webp` → `@Mia`
- `godot-app/assets/cat/gatuno.png` → `@Gatuno`

## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)

Salve cada clipe gerado em `tools/video-packs/soc-s3/clips/`:

1. **`clips/cena1.mp4`** — *Miramos pola ventá*
   > `16:9 720p, 3D Pixar animated style, bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds, @Mia waves cheerfully and introduces the topic with playful sparkles of curiosity while @Gatuno sits beside her tilting his head, vibrant child-friendly colors, soft warm lighting, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`** — *A roupa de hoxe e o teu armario*
   > `16:9 720p, 3D Pixar animated style, bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds, @Mia explores 'A roupa de hoxe e o teu armario' (Tempo: hoxe · Clima: o armario) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`** — *As tres zonas da Terra*
   > `16:9 720p, 3D Pixar animated style, bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds, @Mia explores 'As tres zonas da Terra' (Cálida, temperada e fría) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** — *Natureza pura ou pezas de Lego*
   > `16:9 720p, 3D Pixar animated style, bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds, @Mia explores 'Natureza pura ou pezas de Lego' (Natural vs humanizada) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`** — *Os veciños do teu mundo*
   > `16:9 720p, 3D Pixar animated style, bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds, @Mia explores 'Os veciños do teu mundo' (Ti e os teus: a poboación) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully, vibrant child-friendly colors, soft warm lighting, smooth medium tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

6. **`clips/cena6.mp4`** — *Xa coñeces a idea*
   > `16:9 720p, 3D Pixar animated style, bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds, @Mia gives an encouraging smile and high-fives @Gatuno happily in a warm celebratory mood, vibrant child-friendly colors, soft warm lighting, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Google Music / Lyria)

Opcionalmente salve em `tools/video-packs/soc-s3/musica/trilha_usuario.mp3` (ou `.wav`):

> `Cheerful, calm children's educational background music, warm acoustic guitar, soft marimba, gentle flute, relaxed curious tempo around 100 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Gerar e publicar no perfil mobile

```powershell
python tools/produce_explore_video.py --build soc-s3
python tools/produce_explore_video.py --publish soc-s3 --out-dir tools/video-packs/soc-s3/out
```
