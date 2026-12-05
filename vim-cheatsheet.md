# Vim et sa descendance — antisèche

`Échap` ramène toujours au mode normal · quitter cette aide avec `q`.

Cette antisèche couvre **Vim** et **Neovim** — le même éditeur, réécrit et
modernisé, mêmes touches. Tout ce qui suit vaut pour les deux.

## Le modèle : des modes, et une grammaire

Un éditeur modal ne tape pas du texte en permanence. Il vit en **mode normal**,
où chaque touche est une commande, et l'on n'entre en **mode insertion** que
pour écrire. C'est l'inverse de l'habitude : ici le clavier est une
télécommande, et écrire est l'exception.

| Mode | On y entre par | Ce qu'on y fait |
|---|---|---|
| Normal | `Échap` | Se déplacer, commander (état de repos) |
| Insertion | `i` `a` `o`… | Taper du texte |
| Visuel | `v` `V` `Ctrl`+`V` | Sélectionner avant d'agir |
| Commande | `:` | Enregistrer, quitter, chercher/remplacer |

Le vrai gain n'est pas la liste des touches, c'est qu'elles se **combinent** :

    opérateur + déplacement

`d` supprime, `w` va au mot suivant → `dw` supprime jusqu'au mot suivant.
Le même `d` avec `$` (fin de ligne) donne `d$`, avec `3j` donne `d3j`. On
n'apprend pas trois cents raccourcis, on apprend une dizaine d'opérateurs et
une dizaine de déplacements, et le produit des deux tombe tout seul.

Un chiffre tapé avant répète : `3dd` supprime trois lignes, `5j` descend de
cinq lignes.

## Se déplacer

| Touche | Action |
|---|---|
| `h` `j` `k` `l` | Gauche, bas, haut, droite |
| `w` / `b` | Début du mot suivant / précédent |
| `e` | Fin du mot |
| `0` / `^` / `$` | Début de ligne / premier caractère / fin de ligne |
| `gg` / `G` | Début / fin du fichier |
| `12G` ou `:12` | Aller à la ligne 12 |
| `{` / `}` | Paragraphe précédent / suivant |
| `Ctrl`+`D` / `Ctrl`+`U` | Descendre / monter d'un demi-écran |
| `%` | Sauter à la parenthèse ou l'accolade appariée |
| `f` puis un caractère | Sauter au prochain caractère sur la ligne (`;` répète) |

## Écrire

| Touche | Action |
|---|---|
| `i` / `a` | Insérer avant / après le curseur |
| `I` / `A` | Insérer en début / fin de ligne |
| `o` / `O` | Ouvrir une ligne dessous / dessus |
| `Échap` | Revenir en mode normal |

## Modifier

| Touche | Action |
|---|---|
| `x` | Supprimer un caractère |
| `d` + déplacement | Supprimer jusque-là |
| `dd` | Supprimer la ligne |
| `c` + déplacement | Supprimer **et** passer en insertion |
| `cc` | Remplacer toute la ligne |
| `y` + déplacement | Copier (*yank*) ; `yy` copie la ligne |
| `p` / `P` | Coller après / avant |
| `r` puis un caractère | Remplacer un seul caractère |
| `u` / `Ctrl`+`R` | Annuler / rétablir |
| `.` | Répéter la dernière modification |
| `>>` / `<<` | Indenter / désindenter la ligne |
| `J` | Joindre la ligne suivante à celle-ci |

`.` est la touche la plus rentable de l'éditeur : modifier une fois, puis se
déplacer et appuyer sur `.` autant que nécessaire.

### Les objets de texte

Un opérateur accepte aussi un **objet** au lieu d'un déplacement : `i` pour
*inner* (l'intérieur), `a` pour *around* (avec les délimiteurs).

| Combinaison | Action |
|---|---|
| `diw` | Supprimer le mot sous le curseur |
| `ci"` | Remplacer l'intérieur des guillemets |
| `da(` | Supprimer les parenthèses et leur contenu |
| `cit` | Remplacer l'intérieur d'une balise HTML |
| `yip` | Copier le paragraphe |

## Sélectionner

| Touche | Action |
|---|---|
| `v` | Sélection caractère par caractère |
| `V` | Sélection par lignes |
| `Ctrl`+`V` | Sélection en bloc (rectangle) |
| puis `d` `y` `c` `>` | Agir sur la sélection |

## Chercher et remplacer

| Touche | Action |
|---|---|
| `/motif` puis `Entrée` | Chercher vers l'avant (`?` vers l'arrière) |
| `n` / `N` | Occurrence suivante / précédente |
| `*` | Chercher le mot sous le curseur |
| `:noh` | Éteindre la surbrillance |
| `:%s/vieux/neuf/g` | Remplacer partout dans le fichier |
| `:%s/vieux/neuf/gc` | Idem, en confirmant chaque occurrence |

## Fichiers, fenêtres, sortie

| Commande | Action |
|---|---|
| `:w` | Enregistrer |
| `:q` / `:q!` | Quitter / quitter sans enregistrer |
| `:wq` ou `ZZ` | Enregistrer et quitter |
| `:e fichier` | Ouvrir un fichier |
| `:sp` / `:vs` | Diviser la fenêtre horizontalement / verticalement |
| `Ctrl`+`W` puis direction | Passer d'une fenêtre à l'autre |
| `:bn` / `:bp` / `:ls` | Tampon suivant / précédent / liste |

Le classique « je suis coincé dans Vim » : `Échap` puis `:q!` puis `Entrée`.

## Neovim

**Ce qu'il faut comprendre :** Neovim ne réinvente rien du texte — tout ce qui
précède marche à l'identique. Ce qu'il ajoute, c'est que l'éditeur *comprend*
le code au lieu de le voir comme des caractères. Un serveur de langage (LSP)
tourne à côté et sait où un symbole est défini, qui l'utilise, et ce qui est
cassé. D'où trois familles de touches qui n'existent pas dans Vim :
la navigation par symbole (`g`…), la recherche floue dans le projet, et les
diagnostics.

Deuxième chose à comprendre : la touche **`Espace`** (le *leader*). Tout ce qui
n'est pas du Vim d'origine est rangé derrière elle. Dans une distribution
(LazyVim, AstroNvim, kickstart), appuyer sur `Espace` seul ouvre un menu qui
liste la suite — c'est la porte de sortie quand on ne sait plus.

### Comprendre le code (LSP)

| Touche | Action |
|---|---|
| `gd` | Aller à la définition du symbole |
| `gr` | Lister tous ses usages |
| `K` | Afficher sa documentation |
| `Ctrl`+`O` / `Ctrl`+`I` | Revenir en arrière / repartir en avant |
| `Espace` `c` `a` | Actions possibles (importer, corriger, extraire…) |
| `Espace` `r` `n` | Renommer le symbole partout dans le projet |
| `[d` / `]d` | Erreur ou avertissement précédent / suivant |

`gd` puis `Ctrl`+`O` est le geste de base : aller voir, revenir.

### Se déplacer dans le projet

| Touche | Action |
|---|---|
| `Espace` `Espace` | Chercher un fichier par son nom |
| `Espace` `/` | Chercher un texte dans tous les fichiers |
| `Espace` `e` | Afficher ou masquer l'arborescence |
| `Espace` `b` | Lister les fichiers ouverts |

### Fichiers ouverts, fenêtres, onglets

Trois notions distinctes, source de confusion classique :

- un **tampon** (*buffer*) est un fichier chargé en mémoire ;
- une **fenêtre** est une vue sur un tampon — deux fenêtres peuvent montrer le
  même fichier ;
- un **onglet** est une disposition de fenêtres, pas un fichier.

Fermer une fenêtre (`:q`) ne ferme donc pas le fichier, et inversement.

| Touche | Action |
|---|---|
| `Espace` `b` `d` | Fermer le fichier courant |
| `Ctrl`+`W` puis `v` / `s` | Diviser verticalement / horizontalement |
| `Ctrl`+`W` puis direction | Passer d'une fenêtre à l'autre |
| `Ctrl`+`W` puis `q` | Fermer la fenêtre |

### Terminal

`:term` ouvre un shell dans un tampon. On y tape normalement ; pour en
ressortir sans fermer le shell : `Ctrl`+`\` puis `Ctrl`+`N`.

### La configuration

Tout vit dans `~/.config/nvim/`, en **Lua** (et non en Vimscript).
`init.lua` est le point d'entrée, les greffons sont déclarés en fichiers Lua et
installés par un gestionnaire (lazy.nvim). `:checkhealth` diagnostique une
installation qui se comporte mal, `:Lazy` gère les greffons, `:Mason` les
serveurs de langage.

Les raccourcis `Espace`… ci-dessus sont ceux des distributions courantes ; ils
sont conventionnels, pas gravés dans Neovim. En cas de doute : `Espace`, et
lire le menu.
