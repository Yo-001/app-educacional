---
trigger: always_on
---
# Deploy Obrigatório Após Toda Alteração

Toda alteração, implementação, ajuste ou melhoria feita neste projeto (`app-educacional`) DEVE ser publicada automaticamente ao final da tarefa para que fique disponível no ambiente de testes do usuário:

- **Frontend (`index.html`, `assets/`, etc.):** fazer `git add`, `git commit` e `git push origin main` (que publica no GitHub Pages).
- **Backend (`backend/`, `backend-tts/`):** além do `git push origin main`, fazer o redeploy correspondente no Google Cloud Run (`estudo-exames` / `estudo-tts` no projeto `app-educacional-480001`, região `europe-west1`) e/ou atualizar a VM aplicável.
- Nunca encerrar uma tarefa com alterações apenas locais sem avisar explicitamente caso algum deploy falhe.
