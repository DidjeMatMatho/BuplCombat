extends RefCounted
## Arènes. Monde de 1920 x 1080, y vers le bas, eau vers y = 1010.
## Une plateforme est une capsule : x, y, demi-longueur "h", rayon "r".
## Options : "a" angle (degrés), "sway" déplacement + "period", "spin" (rad/s).
## "theme" choisit l'habillage, "gravity" multiplie la pesanteur.

## sky : fond uni. far/near : deux plans de relief. grass : dessus des plateformes. earth : leur masse.
## air : ce qui vole. decor : ce qui pousse sur les plateformes. light : astre et nuages.
const THEMES := {
	"prairie": {"sky": Color("a8d0c6"), "far": Color("84b39f"), "near": Color("5d8f70"), "grass": Color("d3bd45"),
		"earth": Color("6a4a3a"), "water": Color("2f6277"), "air": "", "decor": "fleurs", "light": Color("f4ecd2")},
	"couchant": {"sky": Color("e8a27c"), "far": Color("cf7b60"), "near": Color("a3524e"), "grass": Color("f0d9a4"),
		"earth": Color("5c313d"), "water": Color("43375a"), "air": "", "decor": "herbes", "light": Color("fbe3b4")},
	"crepuscule": {"sky": Color("7a80a3"), "far": Color("626990"), "near": Color("474c70"), "grass": Color("b5bf97"),
		"earth": Color("2f3049"), "water": Color("23364f"), "air": "", "decor": "champignons", "light": Color("eee7cf")},
	"bonbon": {"sky": Color("efc6cc"), "far": Color("e2a6b4"), "near": Color("cb7f96"), "grass": Color("fbf3e6"),
		"earth": Color("8b4460"), "water": Color("56959c"), "air": "", "decor": "", "light": Color("fbf3e6")},
	"foret": {"sky": Color("cbd6a4"), "far": Color("97b07b"), "near": Color("587d5b"), "grass": Color("d58a3e"),
		"earth": Color("43392f"), "water": Color("33585c"), "air": "feuilles", "decor": "champignons", "light": Color("eef0cf")},
	"temple": {"sky": Color("8db8c4"), "far": Color("d6b88b"), "near": Color("b78d62"), "grass": Color("efe2c2"),
		"earth": Color("7c543c"), "water": Color("2b6877"), "air": "", "decor": "herbes", "light": Color("f8efd6")},
	"volcan": {"sky": Color("6d3436"), "far": Color("8c4238"), "near": Color("45262b"), "grass": Color("9b928a"),
		"earth": Color("2c2326"), "water": Color("ee7430"), "air": "braises", "decor": "", "light": Color("d98a55")},
	"banquise": {"sky": Color("b5ccd6"), "far": Color("dde8e8"), "near": Color("93b2c1"), "grass": Color("fbfaf3"),
		"earth": Color("5d8599"), "water": Color("29465e"), "air": "neige", "decor": "", "light": Color("f8f4e4")},
	"espace": {"sky": Color("232740"), "far": Color("343a5a"), "near": Color("464c6e"), "grass": Color("c6cc97"),
		"earth": Color("686d8a"), "water": Color("7c3d5d"), "air": "", "decor": "antennes", "light": Color("d9b26a")},
	"neon": {"sky": Color("4b3a5e"), "far": Color("654a72"), "near": Color("32263f"), "grass": Color("e2736a"),
		"earth": Color("8b7da6"), "water": Color("1f2d42"), "air": "", "decor": "antennes", "light": Color("f0d9a4")},
}

const LIST: Array[Dictionary] = [
	{"name": "Les Îles", "theme": "prairie", "platforms": [
		{"x": 960, "y": 780, "h": 260, "r": 46},
		{"x": 380, "y": 640, "h": 150, "r": 40},
		{"x": 1540, "y": 640, "h": 150, "r": 40},
		{"x": 960, "y": 460, "h": 150, "r": 36},
		{"x": 560, "y": 300, "h": 90, "r": 32},
		{"x": 1360, "y": 300, "h": 90, "r": 32},
	]},
	{"name": "Les Ascenseurs", "theme": "couchant", "platforms": [
		{"x": 960, "y": 820, "h": 200, "r": 44},
		{"x": 360, "y": 600, "h": 130, "r": 38, "sway": Vector2(0, 170), "period": 7.0},
		{"x": 1560, "y": 600, "h": 130, "r": 38, "sway": Vector2(0, -170), "period": 7.0},
		{"x": 960, "y": 380, "h": 130, "r": 34, "sway": Vector2(240, 0), "period": 9.0},
		{"x": 680, "y": 610, "h": 50, "r": 32},
		{"x": 1240, "y": 610, "h": 50, "r": 32},
	]},
	{"name": "Le Moulin", "theme": "crepuscule", "platforms": [
		{"x": 960, "y": 560, "h": 270, "r": 36, "spin": 0.45},
		{"x": 330, "y": 760, "h": 170, "r": 42},
		{"x": 1590, "y": 760, "h": 170, "r": 42},
		{"x": 330, "y": 400, "h": 100, "r": 34},
		{"x": 1590, "y": 400, "h": 100, "r": 34},
	]},
	{"name": "Les Bulles", "theme": "bonbon", "platforms": [
		{"x": 960, "y": 560, "h": 0, "r": 125},
		{"x": 520, "y": 740, "h": 0, "r": 95},
		{"x": 1400, "y": 740, "h": 0, "r": 95},
		{"x": 260, "y": 430, "h": 0, "r": 80},
		{"x": 1660, "y": 430, "h": 0, "r": 80},
		{"x": 640, "y": 300, "h": 0, "r": 65},
		{"x": 1280, "y": 300, "h": 0, "r": 65},
		{"x": 960, "y": 880, "h": 0, "r": 70},
	]},
	{"name": "L'Escalier", "theme": "foret", "platforms": [
		{"x": 300, "y": 840, "h": 160, "r": 40},
		{"x": 720, "y": 690, "h": 130, "r": 38, "a": -12},
		{"x": 1130, "y": 540, "h": 130, "r": 38, "a": -12},
		{"x": 1560, "y": 380, "h": 160, "r": 40},
		{"x": 1520, "y": 800, "h": 170, "r": 40},
		{"x": 440, "y": 380, "h": 140, "r": 36},
	]},
	{"name": "Les Piliers", "theme": "temple", "platforms": [
		{"x": 300, "y": 640, "h": 130, "r": 48, "a": 90},
		{"x": 740, "y": 700, "h": 130, "r": 48, "a": 90},
		{"x": 1180, "y": 700, "h": 130, "r": 48, "a": 90},
		{"x": 1620, "y": 640, "h": 130, "r": 48, "a": 90},
		{"x": 960, "y": 330, "h": 230, "r": 34},
	]},
	{"name": "Le Cratère", "theme": "volcan", "platforms": [
		{"x": 470, "y": 740, "h": 190, "r": 42, "a": 24},
		{"x": 1450, "y": 740, "h": 190, "r": 42, "a": -24},
		{"x": 960, "y": 860, "h": 110, "r": 40},
		{"x": 960, "y": 560, "h": 70, "r": 34, "sway": Vector2(0, 120), "period": 6.0},
		{"x": 330, "y": 390, "h": 120, "r": 34},
		{"x": 1590, "y": 390, "h": 120, "r": 34},
		{"x": 960, "y": 270, "h": 120, "r": 32},
	]},
	{"name": "La Banquise", "theme": "banquise", "platforms": [
		{"x": 560, "y": 830, "h": 230, "r": 44, "sway": Vector2(0, 26), "period": 5.0},
		{"x": 1360, "y": 830, "h": 230, "r": 44, "sway": Vector2(0, -26), "period": 5.0},
		{"x": 960, "y": 590, "h": 170, "r": 38, "sway": Vector2(130, 0), "period": 10.0},
		{"x": 320, "y": 480, "h": 90, "r": 60},
		{"x": 1600, "y": 480, "h": 90, "r": 60},
		{"x": 960, "y": 310, "h": 60, "r": 46},
	]},
	{"name": "L'Orbite", "theme": "espace", "gravity": 0.62, "platforms": [
		{"x": 960, "y": 560, "h": 0, "r": 145},
		{"x": 480, "y": 420, "h": 80, "r": 30, "spin": 0.6},
		{"x": 1440, "y": 420, "h": 80, "r": 30, "spin": -0.6},
		{"x": 400, "y": 780, "h": 120, "r": 36, "sway": Vector2(120, 0), "period": 8.0},
		{"x": 1520, "y": 780, "h": 120, "r": 36, "sway": Vector2(-120, 0), "period": 8.0},
		{"x": 960, "y": 240, "h": 110, "r": 30},
		{"x": 960, "y": 890, "h": 90, "r": 32},
	]},
	{"name": "Les Toits", "theme": "neon", "platforms": [
		{"x": 280, "y": 800, "h": 90, "r": 60, "a": 90},
		{"x": 1640, "y": 800, "h": 90, "r": 60, "a": 90},
		{"x": 740, "y": 760, "h": 170, "r": 36},
		{"x": 1200, "y": 640, "h": 170, "r": 36},
		{"x": 700, "y": 470, "h": 150, "r": 34},
		{"x": 1260, "y": 330, "h": 150, "r": 34},
		{"x": 330, "y": 330, "h": 110, "r": 32},
		{"x": 1650, "y": 480, "h": 70, "r": 32},
	]},
]
