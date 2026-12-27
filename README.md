# dotfiles

Mon environnement de bureau sur Arch / EndeavourOS : **Hyprland** (config Lua), une barre
**Quickshell** qui fait aussi OSD, centre de contrôle, lanceur, notifications et écran de
verrouillage, et des couleurs tirées du fond d'écran par **pywal** et **matugen**.

## Installer sur une machine neuve

```sh
git clone https://github.com/Hirus-225/dotfiles.git ~/Projets/dotfiles
cd ~/Projets/dotfiles
./install.sh --dry-run     # montre tout ce qui serait fait, ne change rien
./install.sh               # le fait (ajouter --macbook sur le MacBook)
```

Options : `--no-apps` (seulement le bureau, sans les applications), `--macbook` (pilotes Wi-Fi
Broadcom et webcam FaceTime HD), `--only links,theme` (quelques étapes seulement), `-y` (pas de
confirmation de pacman / yay).

Le script est relançable : chaque étape saute ce qui est déjà en place. Il ne s'exécute pas en
root et appelle `sudo` lui-même.

| Étape | Ce qu'elle fait |
|---|---|
| `packages` | Installe les paquets absents de `packages/*.txt` ; installe `yay` s'il manque. |
| `links` | Remplace chaque chemin de `links.txt` par un lien vers ce dépôt. |
| `defaults` | Écrit les délais de veille par défaut, crée `~/Images/Wallpapers`. |
| `services` | Active NetworkManager, Bluetooth, power-profiles-daemon, PipeWire. |
| `theme` | Si aucune palette n'existe : premier passage de pywal + matugen sur un fond. |
| `bar` | Redémarre la barre si ses fichiers ont changé depuis son lancement. |

**Rien n'est écrasé.** Un dossier existant est renommé en `<nom>.bak-<date>` avant d'être
remplacé par le lien. Les fichiers que le dépôt ignore exprès (voir plus bas) sont repris de
l'ancien dossier, pour qu'ils continuent de servir.

## Mettre à jour une machine déjà installée

```sh
cd ~/Projets/dotfiles
git pull
./install.sh
```

Le script ajoute les nouveaux paquets et redémarre la barre : Quickshell ne voit pas à chaud un
fichier ajouté. Ce redémarrage vide l'historique des notifications.

## Écran de connexion (greetd + Quickshell)

Même apparence que l'écran de verrouillage. Les sources sont dans `greeter/` ; à relancer après
chaque modification de ce dossier ou de `.config/quickshell/lock/LockSurface.qml` :

```sh
./install.sh --only greeter
```

Cette étape copie tout dans `/etc/greetd` et `/etc/pam.d/greetd`, mais **n'active rien**. Sur une
machine neuve, désactiver d'abord l'éventuel gestionnaire en place, puis (sans `--now`, qui
fermerait la session en cours) :

```sh
sudo systemctl enable greetd
ls -l /etc/systemd/system/display-manager.service   # doit pointer vers greetd.service
reboot
```

Si l'interface graphique échoue, une invite texte (`agreety`) prend le relais. En dernier recours,
depuis une console (Ctrl+Alt+F3) : se connecter puis lancer `start-hyprland`. Les messages de la
session sont dans `$XDG_RUNTIME_DIR/hyprland-session.log`.

Attention : en mode texte, le clavier suit `/etc/vconsole.conf`, pas la disposition us/mac de
Hyprland. Aperçu sans rien installer : `QS_GREETER_PREVIEW=1 qs -p greeter/quickshell`.

## Comment c'est organisé

Le dépôt reproduit l'arborescence de `$HOME` : `.config/hypr` ici devient `~/.config/hypr`
là-bas, sous forme de **lien symbolique**. Le dépôt est donc la config elle-même : modifier
`~/.config/hypr/...` modifie le dépôt, et il suffit de commiter. Le rechargement à chaud de
Hyprland et de Quickshell marche à travers le lien.

```
install.sh            le script d'installation
links.txt             les chemins liés (dossiers entiers, sauf quelques fichiers)
packages/desktop.txt  le bureau : Hyprland, Quickshell, outils des scripts, polices
packages/apps.txt     applications du quotidien (sautées avec --no-apps)
packages/aur.txt      AUR : pywal, matugen, waypaper, puis les applis après « @apps »
packages/macbook.txt  pilotes du MacBook (avec --macbook)
greeter/              écran de connexion, copié dans /etc/greetd (--only greeter)
.config/…             les configs
.local/…              le sudo de la barre, et les deux fichiers qui désactivent swaync
```

Les docs détaillées de chaque config sont dans `.config/hypr/CLAUDE.md` et
`.config/quickshell/CLAUDE.md`.

## Le mot de passe de sudo

`~/.local/bin/sudo` passe devant `/usr/bin/sudo` et fait demander le mot de passe par une fenêtre
de la barre, qui montre la commande exacte et les essais restants. Hors session graphique, en SSH ou
barre arrêtée, l'invite habituelle revient dans le terminal. Pour s'en passer : `/usr/bin/sudo …`.
Annuler compte comme un échec pour `pam_faillock` (3 échecs = compte bloqué 10 min).

Les applications graphiques (polkit) passent par la même fenêtre. polkit n'accepte qu'un agent par
session, `hyprpolkitagent` ne sert donc plus que de repli. S'il est activé :
`systemctl --user disable --now hyprpolkitagent && qs ipc -c minimal call polkit register`.

## Notes rapides

`Super+E` ouvre une bulle de note : `Ctrl+Entrée` enregistre, `Échap` ferme en gardant le brouillon,
`Ctrl+J` bascule entre une note par fichier et le journal du jour. Les notes sont des fichiers Markdown
dans `~/Documents/01 - Perso/Quick-Notes`, à importer dans Notion.

## Ce qui n'est pas versionné

Voir `.gitignore`. Notamment :

- `.config/hypr/generated/` : écrans, délais de veille et options Hyprland réglés depuis la fenêtre
  Paramètres de la barre. Propres à chaque machine ; sans eux, Hyprland prend la résolution préférée de chaque
  écran et `install.sh` écrit des délais par défaut.
- les signets GTK, les préférences de Thunar (`xfce4/xfconf`), les `*.bak` et archives.
- les **fonds d'écran** : le dépôt est public et leurs licences sont inconnues. Les mettre dans
  `~/Images/Wallpapers`. Sans aucun fond, `install.sh` fabrique un dégradé pour amorcer la palette.

`.config/waybar` et `.config/swaync` restent dans le dépôt comme chemin de retour en arrière, mais
ne sont plus liés : la barre et les notifications sont servies par Quickshell.

## À savoir

- Plusieurs configs contiennent le chemin absolu `/home/zogoue_charles` (l'`@import` des CSS GTK,
  `hyprlock.conf`, `autostart.lua`…). Sous un autre nom d'utilisateur, `install.sh` liste ces
  fichiers à adapter.
- Restent à faire à la main : les connexions (1Password, navigateurs), ouvrir une session
  « Hyprland », et cloner mon dépôt `scripts` (privé) dans `~/Projets/scripts`, dont dépend le
  correctif DNS de la page Réseau. `install.sh` rappelle à la fin ce qui manque.
- Ce dépôt refait l'environnement de travail, pas le système : pour revenir en arrière sur une
  mise à jour qui casse tout, c'est Timeshift.
