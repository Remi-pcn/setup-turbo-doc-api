# Installation de l'API avec Docker Compose

> **Avertissement — NVIDIA uniquement :** cette image est compilée avec le support CUDA et ce déploiement demande un GPU NVIDIA. Il n'est pas prévu pour les GPU AMD ni pour une exécution CPU seule.

## Prérequis

- Un hôte Linux ou une machine virtuelle Linux avec un GPU NVIDIA compatible.
- Un pilote NVIDIA compatible CUDA installé et fonctionnel.
- Docker Engine et Docker Compose v2 installés.
- NVIDIA Container Toolkit installé et configuré pour Docker.
- Un accès au registry Docker contenant l'image de l'API.
- Un serveur MySQL accessible depuis le conteneur API.

### Cas particulier : machine virtuelle avec GPU passthrough

Si le serveur est une machine virtuelle (VM) avec un GPU NVIDIA en passthrough PCIe, le GPU doit être correctement attribué à la VM depuis l'hyperviseur.

Le pilote NVIDIA doit être installé **dans la VM**, et non uniquement sur l'hyperviseur.

Vérifier que le GPU est bien reconnu dans la VM :

```bash
lspci | grep -i nvidia
```

Vérifier que le pilote NVIDIA fonctionne :

```bash
nvidia-smi
```

Cette commande doit afficher la carte graphique, sa mémoire et la version du pilote.

Si `nvidia-smi` ne fonctionne pas, résoudre le problème de passthrough ou d'installation du pilote avant de poursuivre.

> Le passthrough GPU et le NVIDIA Container Toolkit sont deux éléments distincts : le premier rend le GPU accessible à la VM, le second permet aux conteneurs Docker de l'utiliser.

## Installation du NVIDIA Container Toolkit

Le NVIDIA Container Toolkit est nécessaire pour permettre à Docker d'accéder au GPU NVIDIA.

La présence de `nvidia-smi` dans la VM ne signifie pas que Docker peut automatiquement utiliser le GPU.

Les commandes suivantes sont prévues pour Debian et Ubuntu.

### 1. Ajouter le dépôt NVIDIA

```bash
apt-get update
apt-get install -y ca-certificates curl gnupg2

curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
  | gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg

curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
  > /etc/apt/sources.list.d/nvidia-container-toolkit.list
```

### 2. Installer le toolkit

```bash
apt-get update
apt-get install -y nvidia-container-toolkit
```

Vérifier son installation :

```bash
nvidia-ctk --version
```

### 3. Configurer Docker

Configurer NVIDIA Container Toolkit pour Docker :

```bash
nvidia-ctk runtime configure --runtime=docker
```

Cette commande adapte la configuration du daemon Docker pour prendre en charge les GPU NVIDIA.

Redémarrer Docker :

```bash
systemctl restart docker
```

### 4. Générer la configuration CDI

Docker récent peut utiliser CDI (Container Device Interface) pour exposer les périphériques GPU aux conteneurs.

Créer le répertoire et générer la configuration NVIDIA :

```bash
mkdir -p /etc/cdi

nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml
```

Vérifier que les périphériques NVIDIA sont détectés :

```bash
nvidia-ctk cdi list
```

La sortie doit notamment contenir des périphériques de ce type :

```text
nvidia.com/gpu=0
nvidia.com/gpu=all
```

Si la configuration CDI est régénérée après une modification du matériel ou du pilote, relancer la génération.

### 5. Tester l'accès GPU depuis Docker

Exécuter :

```bash
docker run --rm --gpus all \
  nvidia/cuda:13.3.0-cudnn-runtime-ubuntu24.04 \
  nvidia-smi
```

Cette commande doit afficher la carte NVIDIA depuis l'intérieur du conteneur.

Si le test échoue, vérifier :

```bash
nvidia-smi
nvidia-ctk --version
nvidia-ctk cdi list
docker info
```

Ne pas poursuivre le déploiement tant que le test GPU Docker ne fonctionne pas.

> Si Docker renvoie une erreur du type `failed to discover GPU vendor from CDI: no known GPU vendor found`, vérifier en priorité l'installation du NVIDIA Container Toolkit et la génération de `/etc/cdi/nvidia.yaml`.

## Déploiement

Ce dépôt public contient uniquement les fichiers de déploiement. Pour les récupérer dans le dossier séparé du code applicatif :

```bash
set -euo pipefail

DEPLOY_ROOT=/opt/turbo-doc-deploy
INSTALL_URL=https://codeload.github.com/Remi-pcn/setup-turbo-doc-api/tar.gz/refs/heads/main

sudo mkdir -p "$DEPLOY_ROOT/installation" "$DEPLOY_ROOT/data"
sudo chown "$USER":"$USER" "$DEPLOY_ROOT" "$DEPLOY_ROOT/installation" "$DEPLOY_ROOT/data"

curl --fail --location --silent --show-error "$INSTALL_URL" \
  | tar -xz --strip-components=1 -C "$DEPLOY_ROOT/installation"
```

L'archive ne contient que les fichiers suivis dans ce dépôt public; les vrais `.env` et `.registry.env` locaux sont exclus par `.gitignore`. Le dépôt source de l'API et ses secrets ne sont pas nécessaires sur la VM. Les données persistantes restent séparées dans `/opt/turbo-doc-deploy/data/`.

Créer les fichiers d'environnement à partir des exemples dans le dossier de déploiement :

```bash
cd /opt/turbo-doc-deploy/installation
cp -n .env.example .env
cp -n .registry.env.example .registry.env
nano .env .registry.env
```

Le fichier `.env.example` contient les variables du registry, de l'API, de MySQL
et les paramètres SMTP facultatifs.

Remplacer toutes les valeurs d'exemple, notamment :

- `REGISTRY_URL`
- `IMAGE_TAG`
- `ADMIN_TOKEN`
- Les paramètres de connexion MySQL.

Renseigner les identifiants du registry dans `.registry.env` :

```dotenv
REGISTRY_USER=utilisateur-du-registry
REGISTRY_PASSWORD=mot-de-passe-du-registry
```

Restreindre l'accès aux fichiers contenant les secrets :

```bash
chmod 600 .env .registry.env
```

`SETTINGS_PATH` doit rester défini à `/app/persistent/config/settings.json` (valeur du fichier `.env.example`). Si `.env` existe déjà, vérifier et modifier cette valeur avant de redéployer.

Au premier démarrage, l'image crée ce fichier à partir de `app/settings.json.example` et copie le prompt système dans le stockage persistant. Les données de l'API sont accessibles sur l'hôte dans `/opt/turbo-doc-deploy/data/` :

- `runtime/` : réglages, prompt système, historique des conversations et logs ;
- `docs/` : documents téléversés et fichiers/HTML associés aux URLs ;
- `models/` : modèles téléchargés (y compris les caches Hugging Face).

La liste réelle d'URLs (`docs/urls/urlsToFetch.json`) n'est pas créée ni préremplie au démarrage. Tant qu'aucune liste n'a été envoyée, l'API renvoie une liste vide; sa première mise à jour via l'API crée le fichier dans `data/docs/urls/`. Le fichier d'exemple `docs.urls.urlsToFetch.json.example` contient une URL fictive et n'est pas utilisé pour initialiser cette liste.

Le volume Docker nommé `qdrant_data` conserve séparément les données Qdrant.

Les logs sont également envoyés sur la sortie du conteneur et restent consultables avec `docker compose logs -f`. Les fichiers applicatifs sont écrits dans `/opt/turbo-doc-deploy/data/runtime/logs/api.log` et `/opt/turbo-doc-deploy/data/runtime/logs/http.log`.

### Tâches cron

Les scripts `crons/daily.sh` et `crons/weekly.sh` s'exécutent sur l'hôte via `cron` ; ils ne nécessitent ni conteneur ni volume Docker supplémentaire. Configurer leurs paramètres :

```bash
cd /opt/turbo-doc-deploy/installation/crons
mkdir -p /opt/turbo-doc-deploy/data/runtime/logs
cp -n cron.env.example cron.env
nano cron.env
chmod 600 cron.env
```

Renseigner `API_URL` avec l'adresse de l'API accessible depuis l'hôte, `TARGET_EMAIL` avec l'adresse destinataire et `CRON_API_TOKEN` avec la même valeur que `MAIL_API_BEARER_TOKEN` dans `/opt/turbo-doc-deploy/installation/.env`. `CRON_LOG_FILE` est préconfiguré vers `/opt/turbo-doc-deploy/data/runtime/logs/cron.log`. Ce chemin se trouve dans le stockage persistant déjà monté par Compose (`../data/runtime:/app/persistent`) : aucun changement de volume n'est nécessaire. Vérifier que le compte qui exécute cron peut écrire dans ce dossier.

Ajouter les horaires souhaités avec `crontab -e`, par exemple pour une exécution quotidienne à 08 h et hebdomadaire le lundi à 08 h (heure du serveur) :

```cron
0 8 * * * /opt/turbo-doc-deploy/installation/crons/daily.sh
0 8 * * 1 /opt/turbo-doc-deploy/installation/crons/weekly.sh
```

Les lancements, réussites et erreurs des deux scripts sont consignés dans `runtime/logs/cron.log`.

Les dossiers bind-mountés sur l'hôte ne sont pas remis à zéro au redémarrage ou au remplacement du conteneur. Au démarrage, l'image crée les répertoires manquants et copie les réglages et le prompt d'exemple uniquement s'ils n'existent pas déjà; les logs sont ajoutés à la suite. Les fichiers peuvent toutefois être modifiés normalement par l'application. Pensez à sauvegarder régulièrement `/opt/turbo-doc-deploy/data/`; les données Qdrant nécessitent toujours la sauvegarde de son volume Docker.

Lors d'une migration d'un déploiement existant, les fichiers de l'ancien conteneur ne sont pas copiés automatiquement dans ces dossiers. Cette configuration démarre depuis les exemples; les données de l'ancien conteneur ne sont pas importées.

Ne pas publier `.env` ni y mettre des valeurs d'exemple en production.

Les variables `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_USER` et `EMAIL_PASSWORD` ne sont nécessaires que si l'envoi de courriels est utilisé.

`MAIL_API_BEARER_TOKEN` est nécessaire si l'accès aux routes mail se fait avec ce jeton.

### Lancement

Lancer le déploiement depuis le serveur :

```bash
cd /opt/turbo-doc-deploy/installation
bash ./deploy.sh
```

Le script se connecte au registry, exécute les migrations Alembic sur la base configurée, puis démarre Compose, qui récupère l'image avec `pull_policy: always`. Les migrations sont incluses dans l'image de l'API; il n'est pas nécessaire de télécharger le dossier `db/migrations/` séparément.

La migration est exécutée avant le démarrage de l'API. Si elle échoue (par exemple si MySQL est inaccessible ou si l'utilisateur n'a pas les droits de modification du schéma), le script s'arrête sans démarrer la nouvelle version de l'API.

Vérifier l'état des conteneurs :

```bash
docker compose ps
```

Consulter les logs :

```bash
docker compose logs -f
```

Vérifier l'API depuis le serveur :

```bash
curl http://localhost:8000/status
```

## Vérification de l'accès GPU par l'API

Après le démarrage du conteneur API, vérifier que le GPU est visible depuis celui-ci :

```bash
docker compose exec api nvidia-smi
```

Si cette commande fonctionne, le conteneur dispose bien d'un accès au GPU NVIDIA.

Si le service API utilise un nom différent dans `docker-compose.yml`, adapter `api` au nom réel du service.

## Base de données

Le serveur MySQL et la base indiquée par `MYSQL_DATABASE` doivent être créés séparément ; Compose ne lance pas MySQL. La base doit être accessible depuis le conteneur API, et l'utilisateur configuré doit pouvoir créer et modifier les tables et index.

Lors de `bash ./deploy.sh`, Alembic exécute `upgrade head` avant le démarrage de l'API. Cette commande crée ou met à jour le schéma à partir des migrations livrées dans l'image. Elle peut être relancée lors des déploiements suivants : Alembic n'applique que les révisions qui manquent.

Une base neuve doit donc être créée côté MySQL avant le premier déploiement, mais il n'y a pas de données initiales à importer dans le schéma actuel. Ne lancez pas `docker compose up -d` directement pour le premier démarrage : utilisez `deploy.sh` afin que la migration ait lieu avant le lancement de l'API.

## Qdrant

Compose démarre Qdrant dans son propre conteneur et l'API s'y connecte via le nom de service `qdrant` sur le réseau Compose. Son stockage persistant est conservé dans le volume Docker nommé `qdrant_data`; aucune copie manuelle de fichiers Qdrant n'est nécessaire.
