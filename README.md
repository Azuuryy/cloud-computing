# Puff — Rendu de 23 h 42

Plateforme Cloud Computing 101 sur Floci. Infrastructure issue du [starter du cours](https://github.com/ricoleabricot/puff/tree/main/starter) et application [Traefik whoami v1.12.0](https://github.com/traefik/whoami/tree/v1.12.0). Le contexte et les critères sont dans l’[énoncé](https://puff.ricoleabricot.fr/project/).

## Reconstruire sur Floci

Prérequis de la procédure testée sous Linux ou WSL 2 avec intégration Docker Desktop, Docker Compose, Git, AWS CLI v2 et Python 3.9+ avec la base IANA de fuseaux horaires.

```bash
docker compose up -d
source env.sh
bash doctor.sh
export GROUP=g43
export DEADLINE_DATE=YYYY-MM-DD
bash infra/rebuild.sh
bash infra/identity.sh
```

Remplacer `YYYY-MM-DD` par une date de rendu à venir. Le script crée les piles CloudFormation, les alertes, le scaler, les horaires et la page de statut. Le registre ECR, les API AWS et les ressources sont locaux à Floci.

Sous WSL, si Docker tente d’exécuter `docker-credential-desktop.exe` et renvoie `exec format error`, utiliser une configuration de terminal distincte pour les images publiques de ce projet.

```bash
export DOCKER_CONFIG="$(mktemp -d)"
```

Sous Windows, le starter fournit `env.ps1`, `doctor.ps1`, `infra/rebuild.ps1` et `checks/check.ps1`. Python sous Windows peut avoir besoin du paquet `tzdata` pour `Europe/Paris`.

Pour tester rapidement le calendrier, choisir sur la même date deux minutes futures séparées de quelques minutes, en heure de Paris, et exporter `PREWARM_TIME` et `COOLDOWN_TIME` avant la reconstruction. Prévoir le délai de démarrage d’ECS et la précision à la minute de Scheduler.

Les scripts de reconstruction ciblent un environnement vierge. `bash wipe.sh` réinitialise toute cette instance Floci. L’utiliser uniquement avec le simulateur dédié à ce projet.

## Vérifier

```bash
for m in M2 M3 M4 M5; do bash checks/check.sh "$m"; done
bash checks/demo.sh deployer
bash checks/demo.sh pager
bash checks/demo.sh load
bash checks/demo.sh kill
aws scheduler get-schedule --name "$GROUP-prewarm"
aws scheduler get-schedule --name "$GROUP-cooldown"
aws logs filter-log-events --log-group-name "/aws/lambda/$GROUP-scaler" --query "events[].message" --output text
```

L’exercice `load` s’effectue hors fenêtre de préchauffage, avec deux tâches initialement désirées. `kill` arrête une tâche de la plateforme locale et compte les réponses HTTP pendant son remplacement.
