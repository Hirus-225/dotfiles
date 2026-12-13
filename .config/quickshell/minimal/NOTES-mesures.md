# Journal des mesures — Services.qml et Tray.qml

Ces passages étaient en commentaire dans le code. Ils y sont résumés en deux
ou trois lignes, avec un renvoi ici ; le texte d'origine est conservé tel quel
ci-dessous, parce que ce sont des mesures qu'il faudrait refaire à zéro pour
les retrouver.

Contexte : Quickshell 0.3.1 (Arch), Hyprland, swaync 0.12.6, eDP-1 1440x900.

---

## Services.qml

### S1. Coût du singleton chargé en permanence

Ce singleton était réservé au panneau. Il ne l'est plus : Connectivity.qml,
dans la barre, lit wifiAvailable/wifiEnabled/btAvailable/btEnabled pour
afficher l'état des radios en permanence. Les connexions D-Bus vers
NetworkManager et BlueZ sont donc ouvertes dès le démarrage du shell, et non
plus à la première ouverture du panneau.

Ça ne change rien à ce qui coûte. Une connexion D-Bus au repos est passive —
elle ne réveille le processus que lorsqu'un démon émet un signal. Il ne
reste qu'UNE propriété coûteuse, le scan Wi-Fi, et elle n'est plus asservie
à `watchers` mais à un second compteur, `scanners` : ouvrir le panneau ne
lance plus rien, seul l'ouverture du menu Wi-Fi le fait. La découverte
Bluetooth, elle, a disparu.

COÛT MESURÉ. Deux instances de la config lancées simultanément, l'une avec
la bulle, l'autre sans, échantillonnées toutes les 20 s :

    Δt= 20 s   CPU sans + 40 ms   CPU avec + 50 ms   écart +10 ms
    Δt= 41 s   CPU sans + 90 ms   CPU avec +100 ms   écart +10 ms
    Δt= 61 s   CPU sans +130 ms   CPU avec +140 ms   écart +10 ms
    Δt= 82 s   CPU sans +180 ms   CPU avec +190 ms   écart +10 ms

L'écart est CONSTANT : c'est un coût unique au démarrage (l'ouverture des
deux connexions), après quoi les deux pentes sont identiques. La
consommation continue est nulle à la résolution de la mesure — le tick
noyau vaut 10 ms. RSS : 235 à 239 Mo des deux côtés, l'écart changeant de
signe d'un relevé à l'autre, donc dans le bruit.

Ce qui coûte reste le scan, jamais la connexion. Mesuré : scannerEnabled
déclenche un balayage toutes les ~12 s tant qu'il est vrai, et zéro dès
qu'il repasse à faux.

### S2. Ordre de destruction panneau / menu Wi-Fi (les trois garanties)

MESURÉ sur une sonde reproduisant la forme exacte du panneau
(LazyLoader → PanelWindow → Loader → objet feuille), pour les quatre
sorties : fermer le menu seul, fermer le panneau menu encore ouvert,
Qt.quit, et rechargement à chaud. Résultat qui commande tout le reste :
à la destruction du panneau, **le parent est détruit AVANT l'enfant**.
Il existe donc un instant où watchers vaut 0 et scanners vaut encore 1.
Un compteur nu s'y ferait piéger ; d'où trois garanties, pas une.

- GARANTIE 1 — la porte : `scanning = watchers > 0 && scanners > 0`.
- GARANTIE 2 — le filet : `release()` remet `scanners` à zéro, et la
  destruction du panneau arrive EN PREMIER (mesuré).
- GARANTIE 3 — le plancher : aucun compteur ne passe sous zéro.

### S3. PipeWire et PwObjectTracker

PwNodeAudio n'est peuplé que si le node est suivi par un PwObjectTracker.
Sans tracker, mesuré : volume reste à 0 et volumes à [] indéfiniment.

Celui de Services est le SEUL de la config (Volume.qml, qui portait le sien,
a été supprimé). Mesuré : Services.audio est peuplé à t+100 ms (pct=58,
muted=false) sans autre tracker. Le supprimer couperait le son de la bulle
comme du slider du panneau.

### S4. Wi-Fi : propriété optimiste

La propriété est optimiste, contrairement au Bluetooth. Mesuré sous
rfkill : l'écriture pose la valeur demandée localement (relecture
synchrone = true), NetworkManager corrige à t+15 ms, puis exécute
réellement à t+19 ms. Elle reste une source d'état réel parce qu'elle se
corrige seule, sans qu'on le lui demande — mais elle peut afficher l'état
souhaité pendant au plus une frame. Décision assumée : 15 ms sur un cas
rare ne valent pas 20 ms de temps mort sur chaque bascule légitime.

wifiHardwareEnabled ne suit QUE le blocage matériel : mesuré, il est
resté true pendant tout un blocage logiciel rfkill. C'est donc bien la
propriété à interroger pour l'indisponibilité matérielle.

NON TESTÉ : NetworkManager arrêté. Pas de sudo non interactif sur cette
machine pour l'arrêter. Le chemin est structurellement identique aux deux
autres sources absentes (adaptateur Bluetooth nul, swaync éteint) :
`wifi` retombe à null par la boucle de recherche, donc wifiAvailable
devient faux, donc Unavailable. Vérifié par construction, pas par mesure.

### S5. Wi-Fi : la liste sans scan

MESURÉ : scanner ÉTEINT, ce modèle contient déjà exactement les réseaux
connus (total=2, known=2, stable à 811, 2010 et 5010 ms), signalStrength et
connected peuplés. Le menu s'affiche donc plein dès l'ouverture ; le scan ne
fait qu'AJOUTER les inconnus, et à son extinction le modèle retombe aux
connus en 2 ms.

Le binaire de Quickshell refuse connectWithPsk sur les types autres que
WpaPsk / Wpa2Psk / Sae (chaîne trouvée dans /usr/bin/quickshell : « has the
wrong security type for a PSK. ») et se contente d'une ligne de log.

### S6. Bluetooth

Miroir strict, à l'inverse du Wi-Fi. Mesuré sous rfkill : écrire
enabled = true ne déplace pas la propriété, pas même en relecture
synchrone dans le tick de l'écriture. Une écriture qui échoue ne produit
donc aucun mouvement, il n'y a rien à « faire revenir ».

L'état transitoire est natif et réel : Enabling / Disabling durent 154 à
241 ms (mesuré), largement au-dessus du seuil d'attente du Toggle.

Blocked couvre le blocage rfkill. L'énumération ne distingue pas logiciel
et matériel, ce qui est sans conséquence : dans les deux cas l'écriture est
vaine, donc indisponible.

Les appareils CONNUS, sans aucune découverte. Mesuré, `discovering`
jamais mis à vrai : adapter.devices contient déjà les deux appareils de
cette machine à t+810 ms, avec name / icon / paired / bonded / trusted /
connected / state / battery peuplés. BlueZ garde ses appareils connus
comme objets D-Bus persistants — la découverte ne sert qu'à faire
apparaître des INCONNUS.

Le filtre est `paired || bonded || trusted`, et pas `paired` seul :
mesuré, la manette DualSense est trusted=true, paired=false,
bonded=false.

### S7. Tray : qui possède le watcher, et blueman

MESURÉ AVANT D'ÉCRIRE. Sur ce bus, org.kde.StatusNotifierWatcher n'avait
AUCUN propriétaire : Waybar ne tient pas de tray, et le seul nom voisin,
org.x.StatusNotifierWatcher, est un nom DIFFÉRENT — activable, sans
propriétaire, sans rapport pour D-Bus. Le nom était donc libre, et c'est
Quickshell qui le prend en référençant le singleton SystemTray.

ET LE TIROIR N'EST PAS RESTÉ VIDE — la prémisse était fausse, mesuré.
On attendait un tiroir vide au premier lancement, en supposant qu'un
applet ne publie son item qu'à SON démarrage et que blueman, lancé avant
tout watcher, était perdu pour la session jusqu'à un redémarrage manuel.

Ce n'est pas ce qui s'est passé. Dès que le nom a eu un propriétaire, un
item est apparu, sans que rien ne soit relancé :

    RegisteredStatusNotifierItems -> [":1.154/org/blueman/sni"]
    :1.154 = blueman-tray, PID 1953, démarré à 10:19:57
    le shell qui prend le nom : PID 1735, démarré à 10:19:56
    les deux tournent depuis, sans redémarrage (etimes identiques)

Deux corrections à retenir. D'abord ce n'est pas blueman-applet qui
publie l'item mais blueman-tray, un second processus qu'il lance —
regarder le seul blueman-applet sur le bus donnait donc une réponse
juste à une mauvaise question. Ensuite ce processus SURVEILLE
l'apparition du nom au lieu de tester une fois au démarrage : il
s'enregistre à chaud.

Ça ne se généralise pas. Un applet qui, lui, ne teste qu'au démarrage
restera absent, et l'ordre de lancement redeviendra la seule explication
d'un tiroir vide. C'est la première chose à vérifier avant de déboguer
le QML :

    busctl --user get-property org.kde.StatusNotifierWatcher \
      /StatusNotifierWatcher org.kde.StatusNotifierWatcher \
      RegisteredStatusNotifierItems

VÉRIFIÉ à l'exécution : SystemTray.items est un UntypedObjectModel, pas
une liste. Status : Passive = 0, Active = 1, NeedsAttention = 2.

### S8. Luminosité par sysfs

Mesuré : inotify se déclenche bien sur l'attribut sysfs `brightness`, et une
liaison sur text() se réévalue (2777 → 2657 après un brightnessctl
extérieur). intel_backlight est le seul périphérique de /sys/class/backlight.
`atomicWrites: false` est obligatoire — l'écriture atomique passe par un
fichier temporaire puis rename(), impossible sur sysfs.

### S9. swaync : protocole

Ce que dit swaync 0.12.6, vérifié au dbus-monitor :

    SubscribeV2 (ubbb)   = (count, dnd, cc_open, inhibited)   signal
    GetSubscribeData     → (bbub) = (dnd, cc_open, count, inhibited)

`Subscribe (ubb)` existe encore à l'introspection mais n'est PLUS émis :
s'y abonner ne donnerait jamais rien. C'est SubscribeV2 ou rien.

En pratique swaync émet un SubscribeV2 ~20 ms après avoir pris le nom
(mesuré), donc la graine et le signal se croisent. C'est pour ça que la
graine est datée : elle ne s'applique que si aucun signal ne l'a doublée.

### S10. swaync : moniteur contre sondage

Deux instances de la config côte à côte, l'une avec le moniteur, l'autre
sans, sur 6,5 min puis 5 min :

    au repos            CPU du moniteur      0 ms en 6,5 min
                        réveils du moniteur  0,0 / min sur 5 min
                        écart de CPU A↔B     ±10 ms, soit ±1 tick noyau
                        RSS du moniteur      2,7 Mo
    sous rafale         250 notifications envoyées puis refermées,
                        500 événements SubscribeV2 en 8 s :
                        moniteur   30 ms de CPU, 1 réveil par événement
                        shell      100 ms de CPU au-delà du témoin
                        → 0,26 ms et ~2 réveils PAR notification

L'alternative écartée était un sondage périodique par Process one-shot.
Mesurée aussi, forme gatée (porte + GetSubscribeData), par sondage :

    client (sh + 2 busctl)  9,6 réveils   8,85 ms CPU   10,5 ms de latence
    dbus-broker            18,9 réveils   0,80 ms
    swaync                 10,4 réveils   0,90 ms
    ------------------------------------------------------------------
    total                 ~39 réveils    ~10,6 ms CPU  + 3 processus

Un sondage coûte donc autant que 40 notifications reçues, et il le coûte
même quand il ne se passe rien. À 30 s de cadence : 80 réveils/min et un
compteur périmé jusqu'à 30 s. Le moniteur : 0 réveil/min et l'affichage
suit le signal. Le coût du moniteur est proportionnel aux notifications,
celui du sondage au temps qui passe — c'est ce qui tranche.

### S11. swaync : la porte, et ce qui réveille le démon

La porte. Le code de retour de swaync-client vaut 0 même démon mort, et un
`busctl call` réveillerait swaync au lieu de constater son absence. Mesuré
démon arrêté :

    swaync-client -D  → rc=0, 2041 ms, affiche "false"   ment en silence
    busctl GetDnd     → rc=1, 1721 ms, mais ACTIVE swaync
    NameHasOwner      → rc=0,   23 ms, honnête, n'active rien

LA PORTE S'APPLIQUE AUSSI AU MONITEUR, et la commande évidente la viole.
Mesuré, swaync arrêté, en lançant chaque moniteur sur le nom mort :

    gdbus monitor --dest org.erikreider.swaync.cc   → DÉMARRE swaync
    dbus-monitor "…interface='…swaync.cc'…"         → ne démarre rien
    busctl --user monitor org.erikreider.swaync.cc  → ne démarre rien

org.erikreider.swaync.cc a un fichier d'activation D-Bus
(/usr/share/dbus-1/services/), donc tout ce qui RÉSOUT le nom réveille le
démon. `gdbus monitor --dest` pose une surveillance de nom avec
auto-démarrage ; filtrer sur `interface=` ne résout aucun nom, donc
n'active rien — et capte quand même les signaux si swaync arrive après
(vérifié : moniteur lancé démon éteint, puis start, puis notification →
l'événement passe). L'activation n'a lieu qu'AU LANCEMENT du moniteur :
un moniteur déjà en vol ne ressuscite pas le démon (vérifié, swaync
arrêté sous lui, toujours mort à t+10 s).

Piège des règles : `sender=` ET `arg0=` dans la même règle ne délivrent
RIEN en mode moniteur sur dbus-broker (0 NameOwnerChanged reçu, vérifié).
`interface=` + `arg0=` en délivre exactement 2, un par transition.

### S12. swaync : mort avec le shell

`setpriv --pdeathsig TERM` pose PR_SET_PDEATHSIG sur l'enfant avant d'exec.
Trois chemins, tous vérifiés :

    arrêt normal (SIGTERM) → Quickshell tue l'enfant       moniteur MORT
    rechargement à chaud   → l'enfant est relancé, pas dupliqué (1 seul)
    kill -9 du shell       → le noyau signale l'enfant     moniteur MORT

Sans setpriv, mesuré : le kill -9 laisse un dbus-monitor réparenté à
PID 1, qui survit indéfiniment. Quickshell ne pose pas PDEATHSIG
lui-même, et ne le peut pas — SIGKILL n'est pas interceptable.

Watchdog DND : 3 s = 45 fois le pire cas mesuré (66,8 ms).

### S13. Arrêt brutal et état coûteux

Arrêt brutal (kill -9) : le démon nettoie tout seul. Mesuré —
BlueZ révoque la découverte 200 à 400 ms après la déconnexion du
client D-Bus (Discovering: yes → no) ; NetworkManager n'a aucun état
persistant à fuir, scannerEnabled ne fait qu'émettre des demandes de scan
(LastScan se fige à l'instant du kill et ne bouge plus).

---

## Tray.qml

### T1. Pas d'animation de largeur, et c'est un choix

Le contenu du tiroir est détruit au repli (Loader.active) : il n'y a plus
rien à faire glisser une fois le repli commencé. Animer la largeur de la
pastille pendant que son contenu disparaît d'un coup donnerait un mouvement
qui ment sur ce qui se passe — pire que pas de mouvement. Et le rattraper
proprement supposerait de garder le contenu vivant le temps de l'animation,
donc exactement ce que la règle interdit. `clip: true`, qui masquerait le
débordement, est banni pour cette carte.

Reste ce qui ne coûte rien et ne ment pas : la rotation du chevron, une
transformation sur un seul nœud de texte, aucun relayout.

### T2. Loader et non LazyLoader

Vérifié à l'exécution, pas supposé : un LazyLoader { active: true } chargeant
un Rectangle dans un Row a bien construit l'objet — lazy.item non nul — mais
avec parent === null, row.children.length === 0 et row.implicitWidth === 0.
Rien n'entre dans l'arbre visuel. LazyLoader dérive de Reloadable, pas
d'Item : c'est l'outil des fenêtres, pas des éléments de barre. Il charge
aussi en différé — lazy.item était encore nul au Component.onCompleted — ce
qu'on ne veut pas d'un tiroir qui répond à un clic.

### T3. Bug de QQuickLoader : la taille implicite périmée

Il ne se voit qu'au deuxième clic. Mesuré, en instrumentant la bascule
aller-retour :

    replié, jamais ouvert   item=null   implicitWidth=0    → 34 px
    ouvert                  item=Row    implicitWidth=26   → 60 px
    replié APRÈS ouverture  item=null   implicitWidth=26   → 60 px

Le Loader décharge bien son item — item redevient null, le contenu cesse
d'exister — mais il GARDE la taille implicite du dernier item chargé. Qt ne
la remet jamais à zéro (_q_updateSize sort tôt quand il n'y a plus d'item).
La pastille restait donc large de 60 px, vide, après le repli.

Encore une valeur plausible et fausse : rien ne prévient, et les deux états
testés SÉPARÉMENT sont corrects — seul l'aller-retour révèle le défaut. Un
test qui ne fait pas le chemin du retour ne prouve rien ici.

### T4. Pourquoi pas display()

La première version appelait modelData.display(). Le premier clic droit réel
l'a démentie :

    ERROR: Cannot display PlatformMenuEntry as quickshell was
           not started in QApplication mode.

display() ouvre un menu de PLATEFORME, indisponible hors mode QApplication —
et qui, même disponible, serait peint par le style de widgets de Qt, donc
sourd à Theme et à pywal. Le menu est rendu en QML : voir TrayMenu.qml.

QsWindow.itemRect() sert encore, mais seulement à MESURER où se trouve la
cellule dans la barre. Vérifié : renvoie bien un rectangle en coordonnées de
fenêtre (1224,5 26x26).
