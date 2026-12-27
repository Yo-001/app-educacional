class_name ExerciseGenerators
extends RefCounted

const SUBJECT_ORDER: Array[String] = ["mat", "ingles", "cast", "gal", "nat", "soc"]


static func generate_for_subject(subject: String, count: int, dif: int = 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if count <= 0:
		return out
	var subj := subject.strip_edges().to_lower()
	var lvl := clampi(dif, 1, 3)

	if subj == "all" or subj.is_empty():
		for i in range(count):
			var pick_subj: String = SUBJECT_ORDER[i % SUBJECT_ORDER.size()]
			var single := generate_for_subject(pick_subj, 1, lvl)
			if not single.is_empty():
				var item := single[0]
				item["id"] = "gen:%s:%d" % [pick_subj, i]
				out.append(item)
		return out

	for i in range(count):
		var item := _generate_one(subj, i, lvl)
		if not item.is_empty():
			out.append(item)
	return out


static func _generate_one(subj: String, idx: int, lvl: int) -> Dictionary:
	match subj:
		"mat":
			return _gen_mat(idx, lvl)
		"ingles":
			return _gen_ingles(idx, lvl)
		"cast":
			return _gen_cast(idx, lvl)
		"gal":
			return _gen_gal(idx, lvl)
		"nat":
			return _gen_nat(idx, lvl)
		"soc":
			return _gen_soc(idx, lvl)
		_:
			return _gen_mat(idx, lvl)


static func _make_num_opts(ans: int, idx: int) -> Array[String]:
	var deltas: Array[int] = [1, 2, -1, 10, -2, 3, -10]
	var opts: Array[String] = [str(ans)]
	var offset := idx % deltas.size()
	for step in range(deltas.size()):
		if opts.size() >= 4:
			break
		var cand := ans + deltas[(offset + step) % deltas.size()]
		if cand >= 0 and not opts.has(str(cand)):
			opts.append(str(cand))
	while opts.size() < 4:
		opts.append(str(ans + opts.size() + 3))
	return opts


static func _gen_mat(idx: int, lvl: int) -> Dictionary:
	var id_str := "gen:mat:%d" % idx
	var mode := idx % 4
	var is_escri := (idx % 3 == 2)
	var a_val := 0
	var b_val := 0
	var ans := 0
	var q := ""
	var opts: Array[String] = []
	var tipo := "escri" if is_escri else "mc"

	if mode == 0:
		# Suma
		if lvl == 1:
			a_val = 6 + ((idx * 5) % 19)
			b_val = 4 + ((idx * 3) % 14)
		elif lvl == 2:
			a_val = 48 + ((idx * 23) % 140)
			b_val = 27 + ((idx * 17) % 85)
		else:
			a_val = 345 + ((idx * 73) % 620)
			b_val = 185 + ((idx * 47) % 450)
		ans = a_val + b_val
		q = "Calcula: %d + %d = ?" % [a_val, b_val]
		if not is_escri:
			opts = _make_num_opts(ans, idx)
	elif mode == 1:
		# Resta
		if lvl == 1:
			b_val = 3 + ((idx * 3) % 12)
			a_val = b_val + 4 + ((idx * 5) % 15)
		elif lvl == 2:
			b_val = 28 + ((idx * 19) % 75)
			a_val = b_val + 35 + ((idx * 29) % 120)
		else:
			b_val = 165 + ((idx * 43) % 380)
			a_val = b_val + 240 + ((idx * 61) % 600)
		ans = a_val - b_val
		q = "Calcula: %d - %d = ?" % [a_val, b_val]
		if not is_escri:
			opts = _make_num_opts(ans, idx)
	elif mode == 2:
		# Multiplicación
		var max_f := 4 if lvl == 1 else (7 if lvl == 2 else 10)
		a_val = 2 + (idx % max_f)
		b_val = 2 + ((idx * 3 + 1) % max_f)
		ans = a_val * b_val
		q = "¿Cuánto es %d × %d?" % [a_val, b_val]
		if not is_escri:
			opts = _make_num_opts(ans, idx)
	else:
		# Comparación (siempre mc de 4 opciones o número mayor)
		var base := 30 if lvl == 1 else (250 if lvl == 2 else 1400)
		var n1 := base + ((idx * 11) % 40)
		var n2 := n1 + 5 + (idx % 12)
		var n3 := maxi(1, n1 - 7)
		var n4 := maxi(2, n1 - 3)
		ans = n2
		tipo = "mc"
		q = "¿Cuál es el número mayor: %d, %d, %d o %d?" % [n1, n2, n3, n4]
		opts = [str(n2), str(n1), str(n3), str(n4)]

	return {
		"id": id_str,
		"source": "gen",
		"subject": "mat",
		"q": q,
		"a": str(ans),
		"opts": opts,
		"tipo": tipo,
		"dif": lvl,
	}


static func _gen_ingles(idx: int, lvl: int) -> Dictionary:
	var bank_l1: Array[Dictionary] = [
		{"q": "How do you say 'perro' in English?", "a": "Dog", "opts": ["Dog", "Cat", "Bird", "Fish"], "tipo": "mc"},
		{"q": "How do you say 'rojo' in English?", "a": "Red", "opts": ["Red", "Blue", "Green", "Yellow"], "tipo": "mc"},
		{"q": "What number comes after seven?", "a": "Eight", "opts": ["Eight", "Six", "Nine", "Ten"], "tipo": "mc"},
		{"q": "A cat is an animal.", "a": "True", "opts": ["True", "False"], "tipo": "vf"},
		{"q": "How do you say 'azul' in English?", "a": "Blue", "opts": ["Blue", "Pink", "Black", "White"], "tipo": "mc"},
		{"q": "Three plus two equals five.", "a": "True", "opts": ["True", "False"], "tipo": "vf"},
	]
	var bank_l2: Array[Dictionary] = [
		{"q": "Complete: 'I ___ got a green turtle.'", "a": "have", "opts": ["have", "has", "is", "are"], "tipo": "mc"},
		{"q": "Complete: 'She ___ got two brothers.'", "a": "has", "opts": ["has", "have", "do", "am"], "tipo": "mc"},
		{"q": "How do you say 'elefante' in English?", "a": "Elephant", "opts": ["Elephant", "Lion", "Tiger", "Monkey"], "tipo": "mc"},
		{"q": "'Twelve' means 12 in Spanish.", "a": "True", "opts": ["True", "False"], "tipo": "vf"},
		{"q": "What colour do you get mixing red and yellow?", "a": "Orange", "opts": ["Orange", "Purple", "Green", "Grey"], "tipo": "mc"},
		{"q": "Fish can fly in the sky.", "a": "False", "opts": ["True", "False"], "tipo": "vf"},
	]
	var bank_l3: Array[Dictionary] = [
		{"q": "Choose the correct sentence:", "a": "They have got a big dog.", "opts": ["They have got a big dog.", "They has got a big dog.", "They is got a big dog.", "They got has a big dog."], "tipo": "mc"},
		{"q": "Which animal lives in the ocean?", "a": "Dolphin", "opts": ["Dolphin", "Rabbit", "Horse", "Sheep"], "tipo": "mc"},
		{"q": "What is 'twenty' in numbers?", "a": "20", "opts": ["20", "12", "30", "15"], "tipo": "mc"},
		{"q": "'Has he got a bike?' is grammatically correct.", "a": "True", "opts": ["True", "False"], "tipo": "vf"},
		{"q": "How do you say 'morado' in English?", "a": "Purple", "opts": ["Purple", "Brown", "Orange", "Silver"], "tipo": "mc"},
		{"q": "A giraffe has a very short neck.", "a": "False", "opts": ["True", "False"], "tipo": "vf"},
	]
	var pool := bank_l1 if lvl == 1 else (bank_l2 if lvl == 2 else bank_l3)
	var tpl: Dictionary = pool[idx % pool.size()]
	return {
		"id": "gen:ingles:%d" % idx,
		"source": "gen",
		"subject": "ingles",
		"q": str(tpl["q"]),
		"a": str(tpl["a"]),
		"opts": _to_str_array(tpl["opts"]),
		"tipo": str(tpl["tipo"]),
		"dif": lvl,
	}


static func _gen_cast(idx: int, lvl: int) -> Dictionary:
	var bank_l1: Array[Dictionary] = [
		{"q": "¿Cuál es un sinónimo de 'alegre'?", "a": "Contento", "opts": ["Contento", "Triste", "Enfadado", "Cansado"], "tipo": "mc"},
		{"q": "¿Cuál es el antónimo de 'grande'?", "a": "Pequeño", "opts": ["Pequeño", "Enorme", "Alto", "Largo"], "tipo": "mc"},
		{"q": "Ordena las palabras para formar una frase:", "words": ["El", "gato", "duerme", "mucho"], "a": "El gato duerme mucho", "opts": [], "tipo": "ordenar"},
		{"q": "Se escribe 'barco' con 'b'.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "Elige la palabra bien escrita:", "a": "Vaca", "opts": ["Vaca", "Baca", "Baka", "Vaka"], "tipo": "mc"},
	]
	var bank_l2: Array[Dictionary] = [
		{"q": "Elige la palabra bien escrita (g/j):", "a": "Girasol", "opts": ["Girasol", "Jirasol", "Girasoll", "Jirazol"], "tipo": "mc"},
		{"q": "Ordena las palabras para formar una frase:", "words": ["La", "niña", "lee", "un", "cuento"], "a": "La niña lee un cuento", "opts": [], "tipo": "ordenar"},
		{"q": "¿Cuál es el antónimo de 'rápido'?", "a": "Lento", "opts": ["Lento", "Veloz", "Ligero", "Ágil"], "tipo": "mc"},
		{"q": "Elige la palabra correcta (r/rr):", "a": "Perro", "opts": ["Perro", "Peroo", "Pperro", "Perrro"], "tipo": "mc"},
		{"q": "'Bonito' y 'hermoso' son sinónimos.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
	]
	var bank_l3: Array[Dictionary] = [
		{"q": "Ordena las palabras para formar una frase:", "words": ["Los", "pájaros", "cantan", "en", "primavera"], "a": "Los pájaros cantan en primavera", "opts": [], "tipo": "ordenar"},
		{"q": "Elige la palabra bien escrita (b/v):", "a": "Invierno", "opts": ["Invierno", "Inbierno", "Ynvierno", "Inbierrno"], "tipo": "mc"},
		{"q": "¿Cuál es un sinónimo de 'comenzar'?", "a": "Empezar", "opts": ["Empezar", "Terminar", "Acabar", "Cerrar"], "tipo": "mc"},
		{"q": "Elige la palabra bien escrita (g/j):", "a": "Tijeras", "opts": ["Tijeras", "Tigeras", "Tiyeras", "Tigueras"], "tipo": "mc"},
		{"q": "Se escribe 'rr' entre vocales cuando suena fuerte, como en 'carro'.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
	]
	var pool := bank_l1 if lvl == 1 else (bank_l2 if lvl == 2 else bank_l3)
	var tpl: Dictionary = pool[idx % pool.size()]
	var item := {
		"id": "gen:cast:%d" % idx,
		"source": "gen",
		"subject": "cast",
		"q": str(tpl["q"]),
		"a": str(tpl["a"]),
		"opts": _to_str_array(tpl["opts"]),
		"tipo": str(tpl["tipo"]),
		"dif": lvl,
	}
	if tpl.has("words"):
		item["words"] = _to_str_array(tpl["words"])
	return item


static func _gen_gal(idx: int, lvl: int) -> Dictionary:
	var bank_l1: Array[Dictionary] = [
		{"q": "Como se di 'agua' en galego?", "a": "Auga", "opts": ["Auga", "Agüa", "Ouga", "Aga"], "tipo": "mc"},
		{"q": "Cal é o antónimo de 'día' en galego?", "a": "Noite", "opts": ["Noite", "Mañá", "Tarde", "Sol"], "tipo": "mc"},
		{"q": "En galego escríbese 'irmán' con til no 'a'.", "a": "Verdadeiro", "opts": ["Verdadeiro", "Falso"], "tipo": "vf"},
		{"q": "Como se chama a árbore que dá castañas?", "a": "Castiñeiro", "opts": ["Castiñeiro", "Maceira", "Pereira", "Piñeiro"], "tipo": "mc"},
	]
	var bank_l2: Array[Dictionary] = [
		{"q": "Elixe a palabra ben escrita en galego:", "a": "Camiño", "opts": ["Camiño", "Camino", "Caminio", "Camiñó"], "tipo": "mc"},
		{"q": "Cal é a contracción de 'de + o' en galego?", "a": "do", "opts": ["do", "del", "dao", "deo"], "tipo": "mc"},
		{"q": "En galego, 'rapaz' significa neno ou mozo.", "a": "Verdadeiro", "opts": ["Verdadeiro", "Falso"], "tipo": "vf"},
		{"q": "Cal é un sinónimo de 'rápido' en galego?", "a": "Veloz", "opts": ["Veloz", "Lento", "Vagaroso", "Calmo"], "tipo": "mc"},
	]
	var bank_l3: Array[Dictionary] = [
		{"q": "Elixe a palabra galega correcta:", "a": "Bolboreta", "opts": ["Bolboreta", "Mariposa", "Volvoreta", "Borboleta"], "tipo": "mc"},
		{"q": "Cal é a contracción de 'en + a' en galego?", "a": "na", "opts": ["na", "enla", "ena", "da"], "tipo": "mc"},
		{"q": "A palabra 'corazón' leva til na última sílaba.", "a": "Verdadeiro", "opts": ["Verdadeiro", "Falso"], "tipo": "vf"},
		{"q": "Como se escribe o plural de 'animal' en galego?", "a": "Animais", "opts": ["Animais", "Animales", "Animalis", "Animaes"], "tipo": "mc"},
	]
	var pool := bank_l1 if lvl == 1 else (bank_l2 if lvl == 2 else bank_l3)
	var tpl: Dictionary = pool[idx % pool.size()]
	return {
		"id": "gen:gal:%d" % idx,
		"source": "gen",
		"subject": "gal",
		"q": str(tpl["q"]),
		"a": str(tpl["a"]),
		"opts": _to_str_array(tpl["opts"]),
		"tipo": str(tpl["tipo"]),
		"dif": lvl,
	}


static func _gen_nat(idx: int, lvl: int) -> Dictionary:
	var bank_l1: Array[Dictionary] = [
		{"q": "¿Qué parte de la planta absorbe el agua de la tierra?", "a": "La raíz", "opts": ["La raíz", "La hoja", "La flor", "El fruto"], "tipo": "mc"},
		{"q": "Los mamíferos nacen del vientre de su madre.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "¿Con qué sentido escuchamos la música?", "a": "El oído", "opts": ["El oído", "La vista", "El olfato", "El gusto"], "tipo": "mc"},
		{"q": "¿Qué necesitan las plantas para hacer la fotosíntesis?", "a": "Luz del sol, agua y aire", "opts": ["Luz del sol, agua y aire", "Solo piedras", "Nieve y hielo", "Oscuridad total"], "tipo": "mc"},
	]
	var bank_l2: Array[Dictionary] = [
		{"q": "¿Cómo se llaman los animales que tienen columna vertebral?", "a": "Vertebrados", "opts": ["Vertebrados", "Invertebrados", "Herbívoros", "Omnívoros"], "tipo": "mc"},
		{"q": "Los anfibios pueden vivir en el agua y en la tierra.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "¿Qué órgano bombea la sangre por todo el cuerpo?", "a": "El corazón", "opts": ["El corazón", "El estómago", "El pulmón", "El cerebro"], "tipo": "mc"},
		{"q": "¿Qué tipo de animal come solo plantas?", "a": "Herbívoro", "opts": ["Herbívoro", "Carnívoro", "Omnívoro", "Insectívoro"], "tipo": "mc"},
	]
	var bank_l3: Array[Dictionary] = [
		{"q": "¿Qué aparato nos permite respirar oxígeno?", "a": "Aparato respiratorio", "opts": ["Aparato respiratorio", "Aparato digestivo", "Aparato locomotor", "Aparato excretor"], "tipo": "mc"},
		{"q": "Los insectos son animales vertebrados.", "a": "Falso", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "¿Cuál de estos es un animal ovíparo?", "a": "La tortuga", "opts": ["La tortuga", "El perro", "La ballena", "El gato"], "tipo": "mc"},
		{"q": "¿Dónde se encuentran los pulmones?", "a": "En el tórax", "opts": ["En el tórax", "En la cabeza", "En las piernas", "En los brazos"], "tipo": "mc"},
	]
	var pool := bank_l1 if lvl == 1 else (bank_l2 if lvl == 2 else bank_l3)
	var tpl: Dictionary = pool[idx % pool.size()]
	return {
		"id": "gen:nat:%d" % idx,
		"source": "gen",
		"subject": "nat",
		"q": str(tpl["q"]),
		"a": str(tpl["a"]),
		"opts": _to_str_array(tpl["opts"]),
		"tipo": str(tpl["tipo"]),
		"dif": lvl,
	}


static func _gen_soc(idx: int, lvl: int) -> Dictionary:
	var bank_l1: Array[Dictionary] = [
		{"q": "¿Cuál es la estrella que nos da luz y calor?", "a": "El Sol", "opts": ["El Sol", "La Luna", "Marte", "Júpiter"], "tipo": "mc"},
		{"q": "Una montaña es un paisaje de interior.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "¿Qué instrumento usamos para medir la temperatura?", "a": "Termómetro", "opts": ["Termómetro", "Veleta", "Pluviómetro", "Brújula"], "tipo": "mc"},
		{"q": "¿Dónde hay playas y acantilados?", "a": "En la costa", "opts": ["En la costa", "En la cima del monte", "En el desierto", "En una cueva"], "tipo": "mc"},
	]
	var bank_l2: Array[Dictionary] = [
		{"q": "¿Qué instrumento mide la cantidad de lluvia que cae?", "a": "Pluviómetro", "opts": ["Pluviómetro", "Termómetro", "Reloj", "Balanza"], "tipo": "mc"},
		{"q": "La brújula señala siempre hacia el Norte.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "¿Cómo se llama una gran extensión de terreno plano?", "a": "Llanura", "opts": ["Llanura", "Cordillera", "Cabo", "Isla"], "tipo": "mc"},
		{"q": "¿Qué es una isla?", "a": "Tierra rodeada de agua por todas partes", "opts": ["Tierra rodeada de agua por todas partes", "Una montaña muy alta", "Un río largo", "Un bosque grande"], "tipo": "mc"},
	]
	var bank_l3: Array[Dictionary] = [
		{"q": "¿Cómo se llama el movimiento de la Tierra alrededor del Sol?", "a": "Traslación", "opts": ["Traslación", "Rotación", "Elevación", "Vibración"], "tipo": "mc"},
		{"q": "Un año bisiesto tiene 366 días.", "a": "Verdadero", "opts": ["Verdadero", "Falso"], "tipo": "vf"},
		{"q": "¿Qué representa un mapa físico?", "a": "Montañas, ríos y llanuras", "opts": ["Montañas, ríos y llanuras", "Solo carreteras", "Solo edificios", "Solo nubes"], "tipo": "mc"},
		{"q": "¿Cuántas estaciones tiene el año?", "a": "4", "opts": ["4", "2", "6", "12"], "tipo": "mc"},
	]
	var pool := bank_l1 if lvl == 1 else (bank_l2 if lvl == 2 else bank_l3)
	var tpl: Dictionary = pool[idx % pool.size()]
	return {
		"id": "gen:soc:%d" % idx,
		"source": "gen",
		"subject": "soc",
		"q": str(tpl["q"]),
		"a": str(tpl["a"]),
		"opts": _to_str_array(tpl["opts"]),
		"tipo": str(tpl["tipo"]),
		"dif": lvl,
	}


static func _to_str_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw is Array:
		for v in (raw as Array):
			var s := str(v).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out
