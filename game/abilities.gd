extends RefCounted
## Catalogue des pouvoirs. L'indice dans LIST sert d'identifiant réseau.

enum {
	DASH, GRENADE, ARROW, ROCK, BLACK_HOLE, BLINK, GROW,
	SHRINK, MINE, INVISIBLE, GUST, MISSILE, PLATFORM, REVIVE,
}

const SLOTS := 3
const DEFAULT: Array[int] = [DASH, GRENADE, ARROW]

const LIST: Array[Dictionary] = [
	{"name": "Dash", "cd": 3.0, "desc": "Fonce et tue ce que tu touches."},
	{"name": "Grenade", "cd": 3.5, "desc": "Rebondit puis explose."},
	{"name": "Flèche", "cd": 2.5, "desc": "Rapide et mortelle, retombe un peu."},
	{"name": "Rocher", "cd": 6.0, "desc": "Invincible, lourd, écrase les autres."},
	{"name": "Trou noir", "cd": 11.0, "desc": "Aspire tout, même toi."},
	{"name": "Téléport", "cd": 3.5, "desc": "Saute instantanément où tu vises."},
	{"name": "Agrandir", "cd": 3.0, "desc": "Grossit un joueur ou une plateforme."},
	{"name": "Rétrécir", "cd": 3.0, "desc": "Rapetisse un joueur ou une plateforme."},
	{"name": "Mine", "cd": 5.0, "desc": "Se colle et explose à l'approche."},
	{"name": "Invisible", "cd": 9.0, "desc": "Disparais pendant 4 secondes."},
	{"name": "Souffle", "cd": 4.0, "desc": "Repousse joueurs et projectiles."},
	{"name": "Missile", "cd": 6.0, "desc": "Poursuit l'ennemi le plus proche."},
	{"name": "Plateforme", "cd": 5.0, "desc": "Crée un appui temporaire."},
	{"name": "Résurrection", "cd": 20.0, "desc": "Pose un totem : tu y renais une fois."},
]


## Renvoie toujours SLOTS pouvoirs distincts et valides, quoi qu'envoie le client.
static func sanitize(ids: Array) -> Array[int]:
	var out: Array[int] = []
	for v: Variant in ids + DEFAULT + range(LIST.size()):
		if v is int and v >= 0 and v < LIST.size() and not out.has(v):
			out.append(v)
		if out.size() == SLOTS:
			break
	return out


static func random_set() -> Array[int]:
	var ids := range(LIST.size())
	ids.shuffle()
	return sanitize(ids.slice(0, SLOTS))
