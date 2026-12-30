extends RefCounted
## Catalogue des pouvoirs. L'indice dans LIST sert d'identifiant réseau.

enum {
	RANDOM, DASH, GRENADE, BOW, ENGINE, BLINK_GUN, GUST, GROWTH, ROCK, MISSILE,
	SPIKE, TIME_STOP, SMOKE, PLATFORM, REVIVE, ROLL, SHRINK, BLACK_HOLE, INVISIBLE, METEOR,
	THROW, PUSH, TESLA, MINE, TELEPORT, DRILL, GRAPPLE, BEAM, DUPLICATOR, MAGNET,
}

const SLOTS := 3
const DEFAULT: Array[int] = [DASH, GRENADE, BOW]

## Pouvoirs qu'on vise en maintenant la touche, puis qu'on lâche pour tirer.
const AIMED: Array[int] = [GRENADE, BOW, BLINK_GUN, GROWTH, SHRINK, SMOKE, DUPLICATOR]

## "cd" : recharge en secondes. "ground" : utilisable seulement posé au sol.
## "how" : geste à faire, affiché dans le choix des pouvoirs.
const LIST: Array[Dictionary] = [
	{"name": "Hasard", "cd": 0.0, "how": "Surprise", "desc": "Un pouvoir différent tiré au sort à chaque manche."},
	{"name": "Dash", "cd": 4.0, "how": "Appuyer", "desc": "Fonce et tue ce que tu touches."},
	{"name": "Grenade", "cd": 2.25, "how": "Maintenir, lâcher", "desc": "Rebondit 3 s puis explose. Maintiens pour lancer plus fort."},
	{"name": "Arc", "cd": 2.5, "how": "Maintenir, lâcher", "desc": "Flèche mortelle qui se plante dans le décor."},
	{"name": "Moteur", "cd": 3.5, "ground": true, "how": "Appuyer", "desc": "Fusée plantée sur ta plateforme : elle la pousse et la fait pivoter."},
	{"name": "Éclipse", "cd": 2.5, "how": "Maintenir, lâcher", "desc": "Fait disparaître un joueur, un objet ou une plateforme un moment."},
	{"name": "Souffle", "cd": 5.0, "how": "Appuyer", "desc": "Repousse joueurs, projectiles et plateformes."},
	{"name": "Agrandir", "cd": 2.5, "how": "Maintenir, lâcher", "desc": "Rayon qui grossit tout ce qu'il touche."},
	{"name": "Rocher", "cd": 2.0, "how": "Appuyer", "desc": "Boule lourde et invincible qui écrase les autres."},
	{"name": "Missile", "cd": 4.0, "how": "Maintenir pour piloter", "desc": "Guide-le en visant. Lâche : il accélère tout droit."},
	{"name": "Pique", "cd": 3.0, "ground": true, "how": "Appuyer", "desc": "Une pointe jaillit du sol. Vise le sol : elle sort de l'autre côté."},
	{"name": "Stop temps", "cd": 3.0, "how": "Maintenir 9 s", "desc": "Longue charge, puis tout se fige sauf toi pendant 10 s."},
	{"name": "Fumigène", "cd": 3.0, "how": "Maintenir, lâcher", "desc": "Nuages inflammables : la moindre explosion les fait tous sauter."},
	{"name": "Plateforme", "cd": 6.0, "how": "Maintenir pour agrandir", "desc": "Deviens une plateforme orientée vers ta visée, elle reste là."},
	{"name": "Résurrection", "cd": 10.0, "how": "Appuyer", "desc": "Pose un totem : tu y renais une fois."},
	{"name": "Roulade", "cd": 3.5, "how": "Maintenir 1 s, lâcher", "desc": "Prends de l'élan puis roule en écrasant tout."},
	{"name": "Rétrécir", "cd": 2.5, "how": "Maintenir, lâcher", "desc": "Rayon qui rapetisse tout ce qu'il touche."},
	{"name": "Trou noir", "cd": 4.5, "how": "Appuyer", "desc": "Aspire tout, grossit en mangeant, fusionne. Même toi."},
	{"name": "Invisible", "cd": 6.0, "how": "Appuyer", "desc": "Disparais pendant 5 secondes."},
	{"name": "Météore", "cd": 4.0, "how": "Maintenir, lâcher", "desc": "Monte, puis plonge vers ta visée avec une onde de choc."},
	{"name": "Lancer", "cd": 1.0, "ground": true, "how": "Maintenir, lâcher", "desc": "Arrache un bloc du sol, ou ramasse un objet, et jette-le."},
	{"name": "Poussée", "cd": 1.0, "ground": true, "how": "Maintenir + direction", "desc": "Déplace la plateforme sous tes pieds."},
	{"name": "Bobine", "cd": 1.0, "ground": true, "how": "Appuyer", "desc": "Deux bobines se relient par un éclair mortel."},
	{"name": "Mine", "cd": 4.5, "how": "Appuyer", "desc": "Flotte, s'arme en 2 s, puis poursuit qui s'approche."},
	{"name": "Téléport", "cd": 3.0, "how": "Appuyer 2 fois", "desc": "Pose une balise, puis échange ta place avec elle."},
	{"name": "Foreuse", "cd": 4.0, "how": "Maintenir pour piloter", "desc": "Creuse à travers les plateformes et transperce les autres."},
	{"name": "Grappin", "cd": 3.0, "how": "Maintenir pour tirer", "desc": "Accroche décor ou joueur. Maintiens pour te hisser, saute pour lâcher."},
	{"name": "Rayon", "cd": 5.5, "how": "Maintenir", "desc": "Laser mortel que tu fais pivoter, 5 s au plus."},
	{"name": "Copieur", "cd": 4.0, "how": "Maintenir, lâcher", "desc": "Duplique objets et plateformes. Un joueur touché gagne un clone."},
	{"name": "Aimant", "cd": 5.0, "how": "Maintenir, lâcher", "desc": "Attire tout, attrape un objet, puis relance-le."},
]


## Renvoie toujours SLOTS pouvoirs valides, quoi qu'envoie le client.
## Seul le hasard peut être pris plusieurs fois.
static func sanitize(ids: Array) -> Array[int]:
	var out: Array[int] = []
	for v: Variant in ids + DEFAULT + range(1, LIST.size()):
		if v is int and v >= 0 and v < LIST.size() and (v == RANDOM or not out.has(v)):
			out.append(v)
		if out.size() == SLOTS:
			break
	return out


## Remplace chaque « Hasard » par un vrai pouvoir absent du reste du choix.
static func roll(ids: Array) -> Array[int]:
	var pool := range(1, LIST.size()).filter(func(a: int) -> bool: return not ids.has(a))
	pool.shuffle()
	var out: Array[int] = []
	for a: int in ids:
		out.append(pool.pop_back() if a == RANDOM else a)
	return out


static func random_set() -> Array[int]:
	return roll([RANDOM, RANDOM, RANDOM])


static func needs_ground(ability: int) -> bool:
	return LIST[ability].get("ground", false)
