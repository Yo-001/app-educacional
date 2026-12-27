class_name ShopCatalog
extends RefCounted

const CATEGORIES: Array[String] = ["Pegatinas", "Ropa", "Accesorios", "Juegos"]

const ITEMS: Array[Dictionary] = [
	# Pegatinas (14)
	{"id": "selva1", "category": "Pegatinas", "em": "🦁", "name": "León", "price": 15, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "selva2", "category": "Pegatinas", "em": "🐙", "name": "Pulpo", "price": 20, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "selva3", "category": "Pegatinas", "em": "🦄", "name": "Unicornio RARO", "price": 80, "slot": "sticker", "rare": true, "coming_soon": false},
	{"id": "selva4", "category": "Pegatinas", "em": "🐼", "name": "Panda RARO", "price": 120, "slot": "sticker", "rare": true, "coming_soon": false},
	{"id": "stk5", "category": "Pegatinas", "em": "🐯", "name": "Tigre", "price": 15, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk6", "category": "Pegatinas", "em": "🐬", "name": "Delfín", "price": 20, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk7", "category": "Pegatinas", "em": "🦖", "name": "Dino", "price": 30, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk8", "category": "Pegatinas", "em": "🦉", "name": "Búho", "price": 20, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk9", "category": "Pegatinas", "em": "🚀", "name": "Cohete", "price": 30, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk10", "category": "Pegatinas", "em": "🌟", "name": "Estrella RARO", "price": 60, "slot": "sticker", "rare": true, "coming_soon": false},
	{"id": "stk11", "category": "Pegatinas", "em": "🪐", "name": "Planeta", "price": 40, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk12", "category": "Pegatinas", "em": "🍩", "name": "Donut", "price": 15, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk13", "category": "Pegatinas", "em": "🍦", "name": "Helado", "price": 20, "slot": "sticker", "rare": false, "coming_soon": false},
	{"id": "stk14", "category": "Pegatinas", "em": "🧁", "name": "Cupcake", "price": 20, "slot": "sticker", "rare": false, "coming_soon": false},
	# Ropa (12)
	{"id": "roupa1", "category": "Ropa", "em": "🧢", "name": "Gorra azul", "price": 30, "slot": "mia_hat", "rare": false, "coming_soon": false},
	{"id": "roupa2", "category": "Ropa", "em": "🎩", "name": "Chistera", "price": 60, "slot": "mia_hat", "rare": false, "coming_soon": false},
	{"id": "roupa3", "category": "Ropa", "em": "👒", "name": "Sombrero dorado RARO", "price": 150, "slot": "mia_hat", "rare": true, "coming_soon": false},
	{"id": "dress_azul", "category": "Ropa", "em": "👗", "name": "Vestido azul cielo", "price": 40, "slot": "mia_dress", "color": "#60a5fa", "rare": false, "coming_soon": false},
	{"id": "dress_lila", "category": "Ropa", "em": "👗", "name": "Vestido lila mágico", "price": 45, "slot": "mia_dress", "color": "#c084fc", "rare": false, "coming_soon": false},
	{"id": "dress_verde", "category": "Ropa", "em": "👗", "name": "Vestido verde esmeralda", "price": 50, "slot": "mia_dress", "color": "#34d399", "rare": false, "coming_soon": false},
	{"id": "dress_rojo", "category": "Ropa", "em": "❤️", "name": "Vestido rojo rubí", "price": 55, "slot": "mia_dress", "color": "#f43f5e", "rare": false, "coming_soon": false},
	{"id": "dress_dorado", "category": "Ropa", "em": "✨", "name": "Vestido dorado RARO", "price": 120, "slot": "mia_dress", "color": "#fbbf24", "rare": true, "coming_soon": false},
	{"id": "shoe_princesa_rosa", "category": "Ropa", "em": "🥿", "name": "Zapatos de princesa rosa", "price": 35, "slot": "mia_shoes", "rare": false, "coming_soon": false},
	{"id": "shoe_cristal", "category": "Ropa", "em": "👠", "name": "Zapatos de princesa cristal", "price": 45, "slot": "mia_shoes", "rare": false, "coming_soon": false},
	{"id": "shoe_princesa_oro", "category": "Ropa", "em": "✨", "name": "Zapatos dorados RARO", "price": 95, "slot": "mia_shoes", "rare": true, "coming_soon": false},
	{"id": "shoe_bailarina", "category": "Ropa", "em": "🩰", "name": "Bailarinas rosa", "price": 40, "slot": "mia_shoes", "rare": false, "coming_soon": false},
	{"id": "shoe_bailarina_lila", "category": "Ropa", "em": "🩰", "name": "Bailarinas lila", "price": 45, "slot": "mia_shoes", "rare": false, "coming_soon": false},
	{"id": "shoe_botitas", "category": "Ropa", "em": "🥾", "name": "Botitas de estrellas", "price": 50, "slot": "mia_shoes", "rare": false, "coming_soon": false},
	{"id": "pet_lazo", "category": "Ropa", "em": "🎀", "name": "Pajarita Gatuno", "price": 25, "slot": "gatuno_outfit", "rare": false, "coming_soon": false},
	{"id": "pet_casaco_azul", "category": "Ropa", "em": "🧥", "name": "Chaquetita azul Gatuno", "price": 35, "slot": "gatuno_outfit", "rare": false, "coming_soon": false},
	{"id": "pet_capa_real", "category": "Ropa", "em": "🦸", "name": "Capa real Gatuno RARO", "price": 100, "slot": "gatuno_outfit", "rare": true, "coming_soon": false},
	{"id": "pet_principe", "category": "Ropa", "em": "👑", "name": "Traje príncipe Gatuno RARO", "price": 110, "slot": "gatuno_outfit", "rare": true, "coming_soon": false},
	{"id": "pet_shoe_tenis", "category": "Ropa", "em": "👟", "name": "Tenis rojos Gatuno", "price": 35, "slot": "gatuno_shoes", "rare": false, "coming_soon": false},
	{"id": "pet_shoe_bailarina", "category": "Ropa", "em": "🩰", "name": "Bailarinas Gatuno", "price": 40, "slot": "gatuno_shoes", "rare": false, "coming_soon": false},
	{"id": "pet_shoe_botas", "category": "Ropa", "em": "👢", "name": "Botitas Gatuno", "price": 45, "slot": "gatuno_shoes", "rare": false, "coming_soon": false},
	# Accesorios (8)
	{"id": "acc1", "category": "Accesorios", "em": "👓", "name": "Gafas de ver", "price": 30, "slot": "mia_eyes", "rare": false, "coming_soon": false},
	{"id": "acc2", "category": "Accesorios", "em": "🕶️", "name": "Gafas de sol", "price": 35, "slot": "mia_eyes", "rare": false, "coming_soon": false},
	{"id": "acc3", "category": "Accesorios", "em": "🥽", "name": "Gafas de bucear", "price": 45, "slot": "mia_eyes", "rare": false, "coming_soon": false},
	{"id": "acc4", "category": "Accesorios", "em": "🦄", "name": "Cuerno unicornio RARO", "price": 90, "slot": "mia_hat", "rare": true, "coming_soon": false},
	{"id": "acc5", "category": "Accesorios", "em": "👑", "name": "Corona real RARO", "price": 110, "slot": "mia_hat", "rare": true, "coming_soon": false},
	{"id": "acc8", "category": "Accesorios", "em": "🌈", "name": "Arcoíris en la cabeza", "price": 70, "slot": "mia_hat", "rare": false, "coming_soon": false},
	{"id": "acc11", "category": "Accesorios", "em": "🐟", "name": "Pececito Gatuno", "price": 20, "slot": "gatuno_acc", "rare": false, "coming_soon": false},
	{"id": "acc12", "category": "Accesorios", "em": "🍭", "name": "Piruleta", "price": 25, "slot": "mia_mouth", "rare": false, "coming_soon": false},
	# Juegos (8)
	{"id": "memoria", "category": "Juegos", "em": "🧠", "name": "Juego de Memoria", "price": 40, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "lluvia", "category": "Juegos", "em": "🎯", "name": "Lluvia de frutas", "price": 35, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "simon", "category": "Juegos", "em": "🎵", "name": "Simón Gatuno", "price": 50, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "sumas", "category": "Juegos", "em": "➕", "name": "Suma veloz", "price": 45, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "tres", "category": "Juegos", "em": "⭕", "name": "Tres en raya", "price": 25, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "aho", "category": "Juegos", "em": "🔤", "name": "Ahorcado galego", "price": 30, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "p2048", "category": "Juegos", "em": "🔢", "name": "2048", "price": 45, "slot": "game", "rare": false, "coming_soon": false},
	{"id": "minas", "category": "Juegos", "em": "💣", "name": "Buscaminas", "price": 55, "slot": "game", "rare": false, "coming_soon": false},
]


static func get_categories() -> Array[String]:
	var out: Array[String] = []
	for cat in CATEGORIES:
		out.append(cat)
	return out


static func get_all_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in ITEMS:
		out.append(item.duplicate(true))
	return out


static func get_items_by_category(cat: String) -> Array[Dictionary]:
	var target := cat.strip_edges()
	var out: Array[Dictionary] = []
	for item in ITEMS:
		if str(item.get("category", "")) == target:
			out.append(item.duplicate(true))
	return out


static func get_item(item_id: String) -> Dictionary:
	var target := item_id.strip_edges()
	for item in ITEMS:
		if str(item.get("id", "")) == target:
			return item.duplicate(true)
	return {}
