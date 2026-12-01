# Notes du projet Puff

Projet de rattrapage individuel · Nathan · Préfixe de démonstration `g43`
Application [Traefik whoami v1.12.0](https://github.com/traefik/whoami/tree/v1.12.0).

## M0 — Identités

- Un utilisateur pour le participant et un auditeur en lecture seule. La vérification officielle suppose un groupe de trois.
- Auditeur dans Floci. Après une lecture S3 réussie, `CreateBucket` a renvoyé `AccessDenied` pour `s3:CreateBucket`. La clé temporaire utilisée pour la preuve a été supprimée.

## M1 et M2 — Application et réseau

- Deux zones, chacune avec un sous-réseau public pour l’ALB et un sous-réseau privé pour ECS. PostgreSQL RDS est privé et son port 5432 n’accepte que le groupe réseau ECS.
- Un NAT partagé réduit le coût du labo. La perte de sa zone coupe la sortie Internet des deux sous-réseaux privés. En production, un NAT par zone ou des VPC endpoints retireraient cette dépendance.
- Sur Floci, le groupe ECS autorise la plage du bridge Docker utilisée par l’ALB. Sur AWS, la règle de port 80 référencerait exclusivement le groupe de sécurité de l’ALB.
- Whoami sert de cible HTTP et affiche l’identité de la tâche. Il reçoit les paramètres PostgreSQL mais n’exécute aucune requête SQL. Le chemin réseau vers le stockage et le chemin HTTP sont deux éléments distincts de la démo.
- Le déploiement M1 sur VPC par défaut est remplacé par le réseau privé. Les contrôles M1 qui cherchent l’ancien ALB, service et RDS sont historiques.

## M3 — Sécurité et exploitation

- Secrets Manager génère le mot de passe. Le rôle d’exécution ECS permet l’injection du secret et l’écriture des logs. La définition ne contient que la référence au secret.
- Le rôle deployer peut mettre à jour le service et consulter les logs. Dans Floci, il a lu le service ECS g43-app2, puis CreateBucket a renvoyé AccessDenied pour s3:CreateBucket.
- CloudWatch publie l’alarme d’erreurs vers SNS, puis SNS publie dans la file SQS du pager avec une politique limitée à ce topic.

Preuve SQS dans Floci le 1er décembre 2026 à 02 h 08 (Paris). Le message g43-errors portait l’état ALARM et le motif Threshold Crossed: 1 datapoint(s) breaching the threshold. La métrique injectée valait 3.

## M4 — Disponibilité et charge

- Deux tâches ECS couvrent les deux zones. L’ALB contrôle leur santé, et ECS remplace une tâche arrêtée.
- La métrique de charge synthétique déclenche CloudWatch → SNS → Lambda → ECS. Le scaler augmente ou réduit la capacité désirée d’une tâche, bornée de deux à quatre.
- CloudFront sert une page statique depuis S3 indépendamment du chemin applicatif. La page n’ingère aucune donnée utilisateur.
- Floci vérifie la mécanique. Sur AWS, le signal de charge devrait provenir d’une métrique réelle, par exemple `RequestCountPerTarget`, avec un seuil établi par test de charge.

Arrêt volontaire d’une tâche sur g43 dans Floci. 12 sur 12 requêtes ont répondu HTTP 200 pendant le test, et ECS est revenu à deux tâches actives.

Charge mesurée dans Floci le 1er décembre 2026. La métrique 95 a fait passer g43-app2 de 2 à 3 tâches à 02 h 08 min 26 s (ALARM), puis la métrique 10 a ramené le service à 2 tâches à 02 h 09 min 06 s (OK), heure de Paris.

## M5 — Reconstruction

- Deux piles CloudFormation, `network` et `app`, portent la balise `Project`. Le script de reconstruction assemble ensuite les services périphériques du starter et les événements du rendu.
- Les associations entre les tables de routage et les sous-réseaux, puis la dépendance du service ECS au listener de l’ALB, sont deux déclarations particulièrement faciles à rater.

Rebuilt in 74 s sur Floci le 1er décembre 2026, à partir de piles g43 inexistantes. Le script a créé le réseau, le service, le pager, le scaler, les deux horaires et la page de statut.

## Idea

- Le pic arrive entre 23 h 20 et 23 h 42. On compte quatre tâches désirées dès 23 h 15, puis deux à partir de 23 h 45, en heure de Paris.
- Garder quatre tâches toute la semaine a été écarté car l’excédent de capacité aurait un coût permanent. L’alarme de charge seule réagirait une fois le pic déjà commencé.
- Built: `infra/deadline.py` installe deux événements EventBridge Scheduler. Ils invoquent le même scaler que l’alarme. `infra/scaler.py` maintient quatre tâches dans la fenêtre planifiée, y compris si l’alarme repasse à OK.

### Répétition du calendrier sur Floci

Le 1er décembre 2026, la fenêtre a été avancée à 02 h 11–02 h 13, heure de Paris, pour la répétition.

| Heure de Paris | Événement | Capacité ECS désirée |
| --- | --- | --- |
| 02 h 11 min 01 s | EventBridge Scheduler, préchauffage | 2 → 4 |
| 02 h 11 min 38 s | Retour forcé de l’alarme à OK pendant le créneau | 4 → 4 |
| 02 h 13 min 01 s | EventBridge Scheduler, fin de fenêtre | 4 → 2 |

Quatre tâches actives ont été observées à 02 h 11 min 15 s, puis deux à 02 h 13 min 15 s. Les contrôles officiels M2 à M5 ont donné 45 PASS et 0 FAIL sur Floci sous WSL 2.
