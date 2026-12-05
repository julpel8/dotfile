# Sway — antisèche

`Win` = touche Super · `Maj` = Shift · quitter cette aide avec `q`.

## Applications et session

| Raccourci | Action |
|---|---|
| `Win` + `T` | Terminal |
| `Win` + `Espace` | Lanceur d'applications |
| `Win` + `Maj` + `D` | Lancer une commande |
| `Win` + `Tab` | Chercher parmi les fenêtres ouvertes |
| `Win` + `Maj` + `Q` | Fermer la fenêtre |
| `Win` + `Maj` + `V` | Historique du presse-papier |
| `Win` + `Maj` + `X` | Verrouiller l'écran |
| `Win` + `Maj` + `E` | Déconnexion, veille, redémarrage ou arrêt |
| `Win` + `Maj` + `C` ou `R` | Recharger Sway |
| `Win` + `F1` | Afficher cette aide |
| `Win` + `F2` | Antisèche de Vim et Neovim |

## Organisation des fenêtres

### Le modèle : des groupes emboîtés

Un bureau n'est pas une grille libre, c'est un **arbre**. Chaque bureau contient
un groupe, qui contient des fenêtres — et un groupe peut en contenir un autre.
Un groupe s'affiche de quatre façons : en **colonnes** (côte à côte), en
**lignes** (empilées), en **onglets** ou en **pile**. Une colonne, une ligne et
un jeu d'onglets sont donc la même chose vue autrement ; c'est pour ça que
`Win`+`W` ou `Win`+`S` transforment une disposition sans rien déplacer.

Le point qui bloque le plus souvent : **`Win`+`B` et `Win`+`V` ne déplacent
rien**. Ils arment la direction dans laquelle la **prochaine** fenêtre viendra
se poser à côté de celle qui a le focus, en créant au passage un groupe autour
d'elle. Ouvrir un terminal après `Win`+`V`, c'est dire « celui-là en dessous de
celui-ci », et les deux forment désormais un groupe qu'on peut manipuler
d'un bloc.

D'où la manœuvre de base, toujours la même :

1. `Win`+`A` autant de fois qu'il faut pour sélectionner le groupe visé — le
   cadre coloré montre ce qui est sélectionné, `Win`+`Maj`+`A` redescend ;
2. `Win`+`W`, `Win`+`S` ou `Win`+`E` pour changer son affichage.

### Un exemple complet

Éditeur à gauche, deux terminaux empilés à droite :

| | |
|---|---|
| `Win`+`T` | un terminal, seul sur le bureau |
| `Win`+`B` puis ouvrir l'éditeur | il se pose à droite : deux colonnes |
| focus sur le terminal, `Win`+`V` | la prochaine ira **sous** lui |
| `Win`+`T` | deuxième terminal dessous : la colonne gauche est un groupe de deux |
| `Win`+`A` | sélectionne ce groupe de deux |
| `Win`+`W` | il passe en onglets, l'éditeur ne bouge pas |

### Naviguer et déplacer

Les flèches et `H` `J` `K` `L` sont interchangeables.

| Raccourci | Action |
|---|---|
| `Win` + direction | Sélectionner la fenêtre voisine |
| `Win` + `Maj` + direction | Déplacer la fenêtre |
| `Win` + `A` | Sélectionner le groupe parent |
| `Win` + `Maj` + `A` | Redescendre dans le groupe |
| `Win` + `F` | Activer ou quitter le plein écran |

Déplacer une fenêtre la fait d'abord bouger **dans son groupe** ; poussée
au-delà du bord, elle en sort et rejoint le groupe du dessus. C'est la façon
normale de défaire un groupement.

### Construire une disposition

| Raccourci | Action |
|---|---|
| `Win` + `B` | Placer la prochaine fenêtre à droite |
| `Win` + `V` | Placer la prochaine fenêtre en dessous |
| `Win` + `E` | Alterner lignes et colonnes |
| `Win` + `W` | Mettre le groupe en onglets |
| `Win` + `S` | Mettre le groupe en pile |
| `Win` + `M` | Fenêtre active en grand à gauche, les autres en colonne à droite |

`B` et `V` visent la fenêtre qui **va** s'ouvrir ; `E`, `W` et `S` agissent sur
le groupe **déjà** là. Si `W` ou `S` semble tout avaler d'un coup, c'est qu'un
groupe trop haut était sélectionné : `Win`+`Maj`+`A` pour redescendre, et
recommencer.

`Win`+`M` range tout le bureau d'un coup : la fenêtre active prend les trois
quarts de gauche, les autres s'empilent dans une colonne étroite à droite.
C'est un geste ponctuel, pas un mode — sway retuile comme d'habitude ensuite,
et rappuyer sur `Win`+`M` sur une autre fenêtre la fait passer en grand à son
tour, en gardant la largeur si tu l'as réglée à la main.

### Flottant, tiroir et taille

| Raccourci | Action |
|---|---|
| `Win` + `Maj` + `G` | Basculer tuilé ↔ flottant |
| `Win` + `G` | Passer le focus entre tuilé et flottant |
| `Win` + `Maj` + `P` | Ranger la fenêtre dans le tiroir |
| `Win` + `P` | Afficher ou masquer le tiroir |
| `Win` + `Ctrl` + `P` | Sortir la fenêtre du tiroir et la remettre en mode tuilé |
| `Win` + `Ctrl` + flèche | Redimensionner de 60 px |
| `Win` + `R`, puis directions | Mode redimensionnement ; sortir avec `Entrée` ou `Échap` |
| `Win` + glisser clic gauche | Déplacer une fenêtre flottante |
| `Win` + glisser clic droit | Redimensionner à la souris |

## Bureaux

| Raccourci | Action |
|---|---|
| `Win` + `1`…`0` | Aller au bureau 1…10 |
| `Win` + `Maj` + `1`…`0` | Y envoyer la fenêtre |
| `Win` + `Échap` | Revenir au bureau précédent (aller-retour) |

Sur le clavier AZERTY, utilise directement la rangée `&` `é` `"`… sans `Maj` pour
changer de bureau.

## Plusieurs écrans

Ces quatre raccourcis sont sur `H` et `L` **et pas sur les flèches** : `Win` +
`Ctrl` + flèche redimensionne déjà la fenêtre. C'est le seul endroit où les
deux ne sont pas interchangeables.

| Raccourci | Action |
|---|---|
| `Win` + `Ctrl` + `H` / `L` | Passer le focus à l'écran voisin |
| `Win` + `Ctrl` + `Maj` + `H` / `L` | Y envoyer le bureau courant, avec tout ce qu'il contient |

La disposition des écrans est rétablie automatiquement au branchement par
kanshi. Pour ajouter une configuration — écran externe, capot fermé — relever le
nom de la sortie avec `swaymsg -t get_outputs`, puis décommenter et compléter le
profil correspondant dans `~/.config/kanshi/config`. `wdisplays` reste là pour
un réglage ponctuel qu'on ne veut pas garder.

## Captures et touches matérielles

| Raccourci | Action |
|---|---|
| `Impr. écran` | Écran → presse-papier |
| `Maj` + `Impr. écran` | Zone → presse-papier |
| `Win` + `Impr. écran` | Fenêtre active → presse-papier |
| `Ctrl` + `Impr. écran` | Écran → `~/Images` |
| `Ctrl` + `Maj` + `Impr. écran` | Zone → `~/Images` |
| `Win` + `Maj` + `Impr. écran` | Démarrer / arrêter un enregistrement vidéo |
| `Win` + `Ctrl` + `Maj` + `Impr. écran` | Idem, sur une zone choisie |

L'enregistrement s'arrête avec **le même raccourci** que celui qui l'a lancé, et
le fichier part dans `~/Vidéos`. Ne pas tuer wf-recorder autrement : il doit
finir d'écrire le fichier, sinon la vidéo est illisible.

Les touches dédiées gèrent volume, micro, luminosité et lecture multimédia, avec
une jauge à l'écran (SwayOSD).

## Veille et session

| | |
|---|---|
| Fermeture du capot | Verrouille l'écran |
| 5 min d'inactivité | Verrouille l'écran |
| 10 min | Éteint l'écran |

Pour regarder une vidéo sans être interrompu, cliquer l'**œil** dans la barre :
tant qu'il est ouvert et coloré, ni le verrouillage ni l'extinction ne se
déclenchent. Il revient à l'état normal au redémarrage de la barre — donc aussi
au passage en mode nuit.

Brancher une clé USB la monte toute seule (udiskie) et une notification dit où.

