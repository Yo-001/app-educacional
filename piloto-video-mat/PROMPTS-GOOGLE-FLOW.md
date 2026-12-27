# Guia Rápido: Google Flow e Google Music (Piloto de Matemática)

Este guia mostra como gerar os clipes animados opcionais no Google Flow ou usar as ilustrações cinematográficas em `piloto-video-mat/ilustracoes/`.

## 1. Ingredientes de personagem (referências)

Ao executar `python piloto-video-mat/montar_piloto.py` pela primeira vez, os arquivos abaixo ficam prontos para subir como referência de personagem no Google Flow:

- `piloto-video-mat/ingredientes/mia.png` (use como `@Mia`)
- `piloto-video-mat/ingredientes/gatuno.png` (use como `@Gatuno`)

## 2. Gerar os 6 clipes no Google Flow (opcional)

Configuração recomendada no Google Flow:
- **Modelo:** Veo 3.1 Lite (ou Veo 3.1 Fast)
- **Proporção:** `16:9`
- **Resolução:** `720p`
- **Ingredientes anexados:** `mia.png` (`@Mia`) e `gatuno.png` (`@Gatuno`)

Salve os 6 vídeos baixados exatamente com estes nomes dentro de `piloto-video-mat/clips/`:

1. **`clips/cena1.mp4`**
   > `16:9 720p, 3D Pixar animated style, warm cozy magical study room, @Mia is a cheerful young girl smiling excitedly and pointing gently toward the air with sparkles of curiosity, @Gatuno is a cute orange tabby cat sitting beside her tilting his head playfully, soft golden sunlight, vibrant child-friendly colors, gentle camera push-in, no text, no letters, no numbers, no speech, soft ambient sound only`

2. **`clips/cena2.mp4`**
   > `16:9 720p, 3D Pixar animated style, bright wooden table in a cozy kitchen, three woven baskets neatly arranged in a row, each basket holds four shiny red apples, @Mia counts the baskets happily while @Gatuno peeks curiously into one basket, warm lighting, smooth side tracking shot, no text, no letters, no numbers, no speech, soft ambient sound only`

3. **`clips/cena3.mp4`**
   > `16:9 720p, 3D Pixar animated style, charming whimsical kitchen counter, @Mia mixes colorful glowing fruit ingredients in a bowl and then opens a warm oven revealing a delicious golden apple pie with gentle steam, @Gatuno watches amazed wearing a tiny chef pose, cozy warm colors, soft medium shot, no text, no letters, no numbers, no speech, soft ambient sound only`

4. **`clips/cena4.mp4`** *(Canción del 67)*
   > `16:9 720p, 3D Pixar animated style, bright cheerful elementary classroom with colorful wooden desks and sunlit chalkboard, @Mia dances rhythmically while clapping to a fun school beat and @Gatuno bounces happily beside her on a desk with joyful musical sparkles in the air, vibrant warm colors, dynamic smooth camera pan, no text, no letters, no numbers, no speech, soft ambient sound only`

5. **`clips/cena5.mp4`**
   > `16:9 720p, 3D Pixar animated style, sunny magical garden pond with green lily pads in a neat path, a cute friendly green frog hops rhythmically from pad to pad in joyful leaps while @Mia claps gently and @Gatuno watches the frog with big bright eyes, soft daylight, playful low-angle shot, no text, no letters, no numbers, no speech, soft ambient sound only`

6. **`clips/cena6.mp4`**
   > `16:9 720p, 3D Pixar animated style, warm cozy magical study room with soft golden sparkles in the air, @Mia gives a friendly encouraging wave and high-fives @Gatuno who purrs happily, joyful celebratory atmosphere, smooth slow zoom out, no text, no letters, no numbers, no speech, soft ambient sound only`

## 3. Música de fundo (Automática ou Google Music)

Por padrão, o montador gera `piloto-video-mat/musica/trilha_cinematografica.wav` (progressão suave a 104 BPM nas cenas normais e batida animada a 116 BPM na cena 4). Se preferir usar uma faixa externa do Google Music (Lyria), salve-a como `piloto-video-mat/musica/trilha_usuario.mp3` (ou `.wav`):

> `Cheerful, gentle, magical children's educational background music, soft acoustic piano, warm marimba, light pizzicato strings, calm playful tempo around 104 BPM, transitioning to an upbeat playful school beat at 116 BPM for the 67 song, pure instrumental, no vocals, loop-friendly, 90 seconds`

## 4. Montar o vídeo final

```powershell
python piloto-video-mat/montar_piloto.py
```

Os vídeos finais serão gravados em:
- `piloto-video-mat/out/mat-mult-piloto.mp4`
- `piloto-video-mat/out/mat-mult-piloto.ogv`
