extends Node
## Static game content. Every player-facing string is a { "pt": ..., "en": ... } dictionary.

const DAYS := 7
## The story runs for three chapters of DAYS days (DEC-038). Chapter 1 is the season played on chain; chapters 2 and 3 are
## played off chain and are declared as such in the README.
const CHAPTERS := 3
## A line that opens each night of a later week, so the same seven nights read as echoes of the earlier ones.
const WEEK_ECHO := {
	2: {"pt": "Uma semana se passou, e a vila já não é a mesma. Mesmo assim, a noite lembra a anterior.", "en": "A week has passed and the village is not the same. Even so, the night reminds you of the last one."},
	3: {"pt": "A luz aguenta mais uma semana. Os rostos da fila já têm nome, e a noite, um ar de despedida.", "en": "The light holds for another week. The faces in the line have names now, and the night has a feel of farewell."},
}
const START_CASH := 90
const START_TRUST := 5
const MAX_TRUST := 10
const START_STOCK := {"bread": 4, "candle": 4, "oil": 2, "blanket": 1}
## The shop shelf: 2 rows by 3 columns; a slot holds one good, up to SHELF_CAP units (T-023, T-030).
const SHELF_SLOTS := 6
const SHELF_CAP := 5   # units of one good a slot holds
const START_SHELF := [{"good": "bread", "qty": 2}, {"good": "candle", "qty": 2}, {"good": "", "qty": 0}, {"good": "", "qty": 0}, {"good": "", "qty": 0}, {"good": "", "qty": 0}]

const GOODS := ["bread", "candle", "oil", "blanket"]
const BUY_PRICE := {
	"bread": 3, "candle": 2, "oil": 4, "blanket": 6,
	"salt": 1, "matches": 1, "biscuit": 2, "rope": 3, "yarn": 4, "tea": 5, "hooks": 2,
	"flour": 2, "notebook": 3, "paint": 5, "lamp": 12, "lanterns": 4,
}
const SELL_PRICE := {
	"bread": 5, "candle": 4, "oil": 7, "blanket": 10,
	"salt": 3, "matches": 3, "biscuit": 4, "rope": 6, "yarn": 7, "tea": 8, "hooks": 4,
	"flour": 4, "notebook": 6, "paint": 9, "lamp": 20, "lanterns": 9,
}

## The 16 goods of DEC-037. The four staples come first and keep their order: the omen index 0..3 picks the scarce good
## among them (INV-01, the contract and the commitments do not change). GOODS above is the staples list.
const CATALOGUE := ["bread", "candle", "oil", "blanket", "salt", "matches", "biscuit", "rope", "yarn", "tea", "hooks",
	"flour", "notebook", "paint", "lamp", "lanterns"]

## How the supplier offers each good. staple: every day, may be scarce; always: every day; rotating: some days (a pure
## function of season, day and good, so every player of a season sees the same market); work: once the work is built;
## day_min: from that day; festival: from that day, the paper lanterns of the light festival (chapter 3).
const SUPPLY := {
	"bread": {"mode": "staple"}, "candle": {"mode": "staple"}, "oil": {"mode": "staple"}, "blanket": {"mode": "staple"},
	"salt": {"mode": "always"}, "matches": {"mode": "always"},
	"biscuit": {"mode": "rotating"}, "rope": {"mode": "rotating"}, "yarn": {"mode": "rotating"},
	"tea": {"mode": "rotating"}, "hooks": {"mode": "rotating"},
	"flour": {"mode": "work", "work": "bakery"}, "notebook": {"mode": "work", "work": "school"},
	"paint": {"mode": "day_min", "day": 8}, "lamp": {"mode": "rotating", "rare": true},
	"lanterns": {"mode": "festival", "day": 15},
}

## Anonymous customers (DEC-037): they have no relationship level and no portrait yet. They buy the goods that the
## residents alone would never ask for (biscuits, hooks, notebooks). Travellers join in chapter 2 (T-041).
const WALKERS := {
	"neighbours": {
		"name": {"pt": "Uma vizinha", "en": "A neighbour"}, "short": {"pt": "Uma vizinha", "en": "A neighbour"}, "needy": false, "color": Color("a58d74"),
		"wants": ["bread", "candle", "oil", "blanket", "salt", "matches", "biscuit", "rope", "yarn", "tea", "flour", "paint", "lamp", "lanterns"],
		"lines": [
			{"pt": "Passei só para ver se tinha {item}.", "en": "I only came by to see if you had {item}."},
			{"pt": "Bom dia! Preciso de {item}, se não for pedir demais.", "en": "Good morning! I need {item}, if it isn't too much to ask."},
			{"pt": "Sempre compro aqui. Hoje, {item}.", "en": "I always buy here. Today, {item}."},
		],
	},
	"fishermen": {
		"name": {"pt": "Um pescador", "en": "A fisherman"}, "short": {"pt": "Um pescador", "en": "A fisherman"}, "needy": false, "color": Color("5d7f8c"),
		"wants": ["bread", "oil", "salt", "matches", "biscuit", "rope", "hooks", "lamp", "lanterns"],
		"lines": [
			{"pt": "A maré virou cedo. Me vê {item}?", "en": "The tide turned early. Can I have {item}?"},
			{"pt": "Vou sair antes do sol. Preciso de {item}.", "en": "I'm heading out before sunrise. I need {item}."},
			{"pt": "Ontem a rede voltou vazia. Hoje levo {item} e tento de novo.", "en": "Yesterday the net came back empty. Today I take {item} and try again."},
		],
	},
	"children": {
		"name": {"pt": "Uma criança", "en": "A child"}, "short": {"pt": "Uma criança", "en": "A child"}, "needy": false, "color": Color("d9b36a"),
		"wants": ["bread", "biscuit", "hooks", "notebook", "lanterns"],
		"lines": [
			{"pt": "Minha mãe mandou buscar {item}!", "en": "My mum sent me to get {item}!"},
			{"pt": "Tenho umas moedas. Dá para {item}?", "en": "I have a few coins. Is it enough for {item}?"},
			{"pt": "Posso olhar a vitrine antes? Quero {item}.", "en": "Can I look at the window first? I want {item}."},
		],
	},
}

## A resident or an anonymous customer by id.
func person(id: String) -> Dictionary:
	return VILLAGERS[id] if VILLAGERS.has(id) else WALKERS[id]


## Who asks for each good. A good with fewer than three groups would sit on a limited shelf for one buyer (DEC-037).
## The five residents have their own entries in VILLAGERS; the other groups are anonymous.
const CUSTOMER_GROUPS := ["marta", "olavo", "iris", "tino", "nael", "neighbours", "fishermen", "children", "travellers"]
const DEMAND := {
	"bread": ["marta", "tino", "nael", "neighbours", "children", "fishermen"],
	"candle": ["olavo", "iris", "tino", "neighbours"],
	"oil": ["olavo", "nael", "fishermen", "neighbours"],
	"blanket": ["iris", "neighbours", "travellers"],
	"salt": ["marta", "nael", "fishermen", "neighbours"],
	"matches": ["olavo", "iris", "neighbours", "fishermen", "travellers"],
	"biscuit": ["fishermen", "travellers", "children", "neighbours"],
	"rope": ["nael", "fishermen", "olavo", "neighbours", "travellers"],
	"yarn": ["iris", "neighbours", "travellers"],
	"tea": ["iris", "marta", "olavo", "neighbours", "travellers"],
	"hooks": ["nael", "fishermen", "tino", "children"],
	"flour": ["marta", "neighbours", "tino"],
	"notebook": ["tino", "children", "olavo", "travellers"],
	"paint": ["neighbours", "olavo", "marta", "iris"],
	"lamp": ["olavo", "nael", "fishermen", "neighbours", "travellers"],
	"lanterns": ["marta", "olavo", "iris", "tino", "nael", "neighbours", "fishermen", "children", "travellers"],
}

# pt/en: [singular, plural]; "scarce" is the noun phrase used in the night texts.
const GOOD := {
	"bread": {
		"pt": ["pão", "pães"], "en": ["loaf of bread", "loaves of bread"],
		"scarce": {"pt": "pão", "en": "bread"},
		"color": Color("c98b4b"),
	},
	"candle": {
		"pt": ["vela", "velas"], "en": ["candle", "candles"],
		"scarce": {"pt": "velas", "en": "candles"},
		"color": Color("f1e2a6"),
	},
	"oil": {
		"pt": ["frasco de óleo", "frascos de óleo"], "en": ["flask of oil", "flasks of oil"],
		"scarce": {"pt": "óleo", "en": "lamp oil"},
		"color": Color("d9a441"),
	},
	"blanket": {
		"pt": ["cobertor", "cobertores"], "en": ["blanket", "blankets"],
		"scarce": {"pt": "cobertores", "en": "blankets"},
		"color": Color("b4533a"),
	},
	"salt": {"pt": ["sal grosso", "sal grosso"], "en": ["coarse salt", "coarse salt"], "color": Color("d8d4cc")},
	"matches": {"pt": ["caixa de fósforos", "caixas de fósforos"], "en": ["box of matches", "boxes of matches"], "color": Color("c7473a")},
	"biscuit": {"pt": ["biscoito de bordo", "biscoitos de bordo"], "en": ["sea biscuit", "sea biscuits"], "color": Color("c9a56b")},
	"rope": {"pt": ["rolo de corda", "rolos de corda"], "en": ["coil of rope", "coils of rope"], "color": Color("a88c5d")},
	"yarn": {"pt": ["novelo de lã", "novelos de lã"], "en": ["ball of wool yarn", "balls of wool yarn"], "color": Color("8aa5b8")},
	"tea": {"pt": ["pacote de chá de ervas", "pacotes de chá de ervas"], "en": ["packet of herbal tea", "packets of herbal tea"], "color": Color("7c9a5e")},
	"hooks": {"pt": ["cartela de anzóis", "cartelas de anzóis"], "en": ["card of fish hooks", "cards of fish hooks"], "color": Color("9aa2a8")},
	"flour": {"pt": ["saco de farinha", "sacos de farinha"], "en": ["sack of flour", "sacks of flour"], "color": Color("ece3cf")},
	"notebook": {"pt": ["caderno com lápis", "cadernos com lápis"], "en": ["notebook and pencil", "notebooks and pencils"], "color": Color("d9c38a")},
	"paint": {"pt": ["lata de cal e tinta", "latas de cal e tinta"], "en": ["tin of lime and paint", "tins of lime and paint"], "color": Color("e8e3d3")},
	"lamp": {"pt": ["lampião", "lampiões"], "en": ["lamp", "lamps"], "color": Color("e0a93a")},
	"lanterns": {"pt": ["lanterna de papel", "lanternas de papel"], "en": ["paper lantern", "paper lanterns"], "color": Color("f2c4a0")},
}

const VILLAGERS := {
	"marta": {
		"name": {"pt": "Marta, a padeira", "en": "Marta, the baker"},
		"short": {"pt": "Marta", "en": "Marta"},
		"wants": ["bread", "salt", "tea", "flour", "paint"], "needy": false, "color": Color("d98c5f"),
		"lines": [
			{"pt": "Preciso de {item}. Rápido, por favor.", "en": "I need {item}. Quickly, please."},
			{"pt": "Bom dia! Hoje vou precisar de {item}.", "en": "Morning! I'll need {item} today."},
			{"pt": "Trouxe um sorriso e uma lista curta: {item}. Como vai a loja?", "en": "I brought a smile and a short list: {item}. How's the shop?"},
		],
		"fate": [
			{"pt": "Marta parou de falar com você. A porta da padaria fecha antes de você dizer bom dia.", "en": "Marta stopped talking to you. The bakery door closes before you can say good morning."},
			{"pt": "Marta ainda acena da porta da padaria, às vezes.", "en": "Marta still waves from the bakery door, sometimes."},
			{"pt": "Marta deixa um pão quente no seu balcão todas as manhãs, sem dizer nada.", "en": "Marta leaves a warm loaf on your counter every morning, without a word."},
		],
	},
## The lighthouse captain. The id `olavo` and the art files `olavo_*.png` keep the old name (DEC-036); the player sees Captain Rui.
	"olavo": {
		"name": {"pt": "Capitão Rui", "en": "Captain Rui"},
		"short": {"pt": "Rui", "en": "Rui"},
		"wants": ["oil", "candle", "matches", "rope", "tea", "notebook", "paint", "lamp"], "needy": false, "color": Color("5f7f9a"),
		"lines": [
			{"pt": "{item}. Sem conversa.", "en": "{item}. No small talk."},
			{"pt": "Capitão Rui aqui. Me vê {item}.", "en": "Captain Rui here. Give me {item}."},
			{"pt": "Amigo! Preciso de {item}. O farol agradece.", "en": "Friend! I need {item}. The lighthouse thanks you."},
		],
		"fate": [
			{"pt": "O capitão deixou o farol. Dizem que foi embora na primeira balsa.", "en": "The captain left the lighthouse. They say he took the first ferry out."},
			{"pt": "O capitão mantém o farol aceso, mas não olha mais para a sua janela.", "en": "The captain keeps the light on, but no longer looks at your window."},
			{"pt": "O capitão acende o farol todas as noites e, às vezes, pisca duas vezes para a sua janela.", "en": "The captain lights the lamp every night and, sometimes, blinks it twice toward your window."},
		],
	},
	"iris": {
		"name": {"pt": "Dona Iris", "en": "Mrs. Iris"},
		"short": {"pt": "Iris", "en": "Iris"},
		"wants": ["candle", "blanket", "matches", "yarn", "tea", "paint"], "needy": false, "color": Color("9b7bb0"),
		"lines": [
			{"pt": "Vim pelo de sempre: {item}.", "en": "I came for the usual: {item}."},
			{"pt": "Boa tarde, querido. Me separe {item}, por favor.", "en": "Good afternoon, dear. Set aside {item} for me, please."},
			{"pt": "Trouxe bolo de fubá! E vim por {item}, é claro.", "en": "I brought cornmeal cake! And I came for {item}, of course."},
		],
		"fate": [
			{"pt": "Dona Iris fechou a cortina da janela que dá para a sua loja.", "en": "Mrs. Iris closed the curtain on the window that faces your shop."},
			{"pt": "Dona Iris ainda borda perto da janela, mas só cumprimenta de longe.", "en": "Mrs. Iris still embroiders by the window, but only greets from afar."},
			{"pt": "Dona Iris bordou o nome da sua loja numa toalha e pendurou na vila.", "en": "Mrs. Iris embroidered your shop's name on a cloth and hung it in the village."},
		],
	},
	"tino": {
		"name": {"pt": "Tino", "en": "Tino"},
		"short": {"pt": "Tino", "en": "Tino"},
		"wants": ["bread", "candle", "hooks", "flour", "notebook"], "needy": true, "color": Color("e0b04a"),
		"lines": [
			{"pt": "... {item}. Tenho moedas contadas.", "en": "... {item}. I've got exact change."},
			{"pt": "Oi! Mamãe mandou buscar {item}.", "en": "Hi! Mom sent me for {item}."},
			{"pt": "Você de novo! Vim buscar {item}, e depois posso ficar olhando o farol daqui?", "en": "You again! I came for {item}, and can I stay and watch the lighthouse from here after?"},
		],
		"fate": [
			{"pt": "Tino cresceu depressa. Passa pela loja sem olhar.", "en": "Tino grew up fast. He walks past the shop without looking."},
			{"pt": "Tino ainda passa pela loja, mas já não pergunta do farol.", "en": "Tino still drops by the shop, but no longer asks about the lighthouse."},
			{"pt": "Tino diz a quem quiser ouvir que vai ter uma loja igual à sua.", "en": "Tino tells anyone who'll listen he'll have a shop just like yours."},
		],
	},
	"nael": {
		"name": {"pt": "Nael, o pescador", "en": "Nael, the fisherman"},
		"short": {"pt": "Nael", "en": "Nael"},
		"wants": ["oil", "bread", "salt", "rope", "hooks", "lamp"], "needy": false, "color": Color("6aa08f"),
		"lines": [
			{"pt": "{item}. Maré não espera.", "en": "{item}. Tide doesn't wait."},
			{"pt": "Pesca ruim hoje. Mas preciso de {item}.", "en": "Bad catch today. But I need {item}."},
			{"pt": "Peguei uma tainha enorme! Ah, e preciso de {item}.", "en": "Caught a huge mullet! Oh, and I need {item}."},
		],
		"fate": [
			{"pt": "Nael passou a pescar mais longe e a comprar no continente.", "en": "Nael fishes farther out now and buys on the mainland."},
			{"pt": "Nael ainda compra na loja, mas de cabeça baixa.", "en": "Nael still buys at the shop, head down."},
			{"pt": "Nael deixa o primeiro peixe do dia na sua porta, desde aquela noite.", "en": "Nael has left the first fish of the day at your door ever since that night."},
		],
	},
}

# Lines that the shop remembers once a flag is set (shown in the summary and in the epilogue).
const MEMORY := {
	"gouged": {"pt": "Quem pagou o dobro na primeira tempestade ainda lembra.", "en": "Those who paid double in the first storm still remember."},
	"shared_storm": {"pt": "Na primeira tempestade, você dividiu o que tinha.", "en": "In the first storm, you shared what you had."},
	"locked_door": {"pt": "Na primeira tempestade, a porta ficou trancada.", "en": "In the first storm, the door stayed locked."},
	"sold_stranger": {"pt": "O estranho levou o seu óleo, e ninguém sabe para quê.", "en": "The stranger took your oil, and nobody knows what for."},
	"refused_stranger": {"pt": "O estranho de capa foi embora sem o óleo.", "en": "The caped stranger left without the oil."},
	"asked_stranger": {"pt": "O estranho falou de luzes falsas, e você ainda pensa nisso.", "en": "The stranger spoke of false lights, and you still think about it."},
	"exposed_olavo": {"pt": "Você contou o segredo do capitão à vila.", "en": "You told the village the captain's secret."},
	"hid_olavo": {"pt": "Você guardou o segredo do capitão.", "en": "You kept the captain's secret."},
	"helped_olavo": {"pt": "Você deu óleo ao capitão para o farol não apagar mais cedo.", "en": "You gave the captain oil so the lighthouse wouldn't go dark early."},
	"helped_fever": {"pt": "Na febre, você deu o que tinha à mãe de Tino.", "en": "During the fever, you gave Tino's mother what you had."},
	"sold_fever": {"pt": "Na febre, você vendeu pelo preço justo.", "en": "During the fever, you sold at a fair price."},
	"sent_away": {"pt": "Na febre, você mandou procurar o médico da cidade.", "en": "During the fever, you sent them to the town doctor."},
	"salvaged": {"pt": "Você ficou com as caixas do naufrágio.", "en": "You kept the crates from the shipwreck."},
	"returned_cargo": {"pt": "Você devolveu a carga do naufrágio.", "en": "You returned the shipwreck cargo."},
	"shared_cargo": {"pt": "Você repartiu a carga do naufrágio com a vila.", "en": "You shared the shipwreck cargo with the village."},
	"lit_beach": {"pt": "Você acendeu lampiões na praia e os barcos voltaram.", "en": "You lit lamps on the beach and the boats came back."},
	"waited": {"pt": "Na noite do farol apagado, você esperou na loja.", "en": "On the night the lighthouse went out, you waited in the shop."},
	"called_village": {"pt": "A vila acudiu quando você chamou.", "en": "The village came when you called."},
	"nobody_came": {"pt": "Você chamou a vila e ninguém veio.", "en": "You called the village and nobody came."},
	"marta_starter_lost": {"pt": "Você ficou com a Marta no dia em que a massa-mãe não subiu.", "en": "You stayed with Marta the day her starter did not rise."},
	"marta_shelf": {"pt": "O pão da Marta passou um tempo na sua prateleira.", "en": "Marta's bread sat on your shelf for a while."},
	"marta_jar": {"pt": "A Marta lhe deu um pote da massa nova.", "en": "Marta gave you a jar of the new starter."},
	"rui_diary": {"pt": "Você viu o diário do farol e não disse nada.", "en": "You saw the lighthouse diary and said nothing."},
	"rui_aurora": {"pt": "Você sabe por que o capitão guarda óleo.", "en": "You know why the captain saves oil."},
	"rui_blink": {"pt": "O farol e a sua janela trocam duas piscadas.", "en": "The lighthouse and your window trade two blinks."},
	"nael_tide": {"pt": "O Nael disse que a maré não espera ninguém.", "en": "Nael said the tide waits for no one."},
	"nael_mullet": {"pt": "Você pesou a tainha enorme do Nael.", "en": "You weighed Nael's enormous mullet."},
	"nael_first_fish": {"pt": "O primeiro peixe do dia chega à sua porta.", "en": "The first fish of the day reaches your door."},
	"quay_built_memory": {"pt": "Você viu o primeiro barco encostar no cais novo.", "en": "You saw the first boat dock at the new quay."},
	"bakery_built_memory": {"pt": "Você sentiu o primeiro cheiro de pão da padaria nova.", "en": "You smelled the first bread of the new bakery."},
	"school_built_memory": {"pt": "Você ouviu o sino da escola tocar pela primeira vez.", "en": "You heard the school bell ring for the first time."},
	"lantern_built_memory": {"pt": "Você ajudou a acender a lanterna da vila.", "en": "You helped light the village lantern."},
	"lena_letters": {"pt": "Lena lhe trouxe uma carta do antigo faroleiro, que você ainda não leu.", "en": "Lena brought you a letter from the old lighthouse keeper that you haven't read yet."},
	"caio_painter": {"pt": "Um pintor deixou um farol secando na parede da loja.", "en": "A painter left a lighthouse drying on the wall of the store."},
	"helena_doctor": {"pt": "Você sabe o caminho até a casa da Dra. Helena.", "en": "You know the way to Dr. Helena's house."},
	"first_light": {"pt": "Na primeira semana, a sua janela acendeu.", "en": "In the first week your window lit up."},
	"iris_embroidery": {"pt": "Você viu a Dona Iris bordar nomes num pano azul.", "en": "You watched Dona Iris stitch names onto a blue cloth."},
	"iris_names": {"pt": "Você ajudou a Dona Iris a lembrar os nomes dos barcos.", "en": "You helped Dona Iris remember the names of the boats."},
	"iris_cloth": {"pt": "O nome da sua loja foi bordado no pano da janela.", "en": "Your store's name was stitched onto the window cloth."},
	"tino_window": {"pt": "O Tino quer ver a loja lá de cima do farol.", "en": "Tino wants to see the shop from the top of the lighthouse."},
	"tino_tin": {"pt": "O Tino lhe mostrou a lata de moedas dele.", "en": "Tino showed you his coin tin."},
	"tino_notebook": {"pt": "O Tino leu o seu caderno do farol em voz alta.", "en": "Tino read your lighthouse notebook aloud."},
	"berenice_books": {"pt": "A contadora da cidade leu o seu caderno e deixou um guarda-chuva na porta.", "en": "The town accountant read your notebook and left an umbrella at the door."},
	"lena_letters_2": {"pt": "A Lena entrega cartas mesmo para quem já se foi.", "en": "Lena delivers letters even to those who are gone."},
	"broker_returns": {"pt": "O Corretor da Maré voltou com um papel e foi embora com ele.", "en": "The Tide Broker came back with a paper and left with it."},
	"ruth_wreck": {"pt": "A Ruth só queria saber se o mar tinha devolvido a caixinha dela.", "en": "Ruth only wanted to know whether the sea had returned her little box."},
	"lena_letters_3": {"pt": "A última carta do antigo faroleiro diz que, se a sua luz está acesa, está tudo certo.", "en": "The old keeper's last letter says that if your light is on, all is well."},
	"stranger_returns": {"pt": "O estranho de capa coloca lamparinas nas pedras do baixio.", "en": "The caped stranger puts small lamps on the shoal's rocks."},
	"vidal_tourists": {"pt": "Os Vidal vieram para a festa da luz e prometeram voltar.", "en": "The Vidals came for the light festival and promised to return."},
	"close_ch2": {"pt": "No inverno, as luzes da vila ficaram acesas por mais tempo.", "en": "In winter the village lights stayed on longer."},
	"festival_light": {"pt": "Você viu as lanternas de papel subirem na festa da luz.", "en": "You watched the paper lanterns rise at the light festival."},
	"inauguration": {"pt": "Na temporada 1, a vila inaugurou a loja com você.", "en": "In season 1 the village opened the shop with you."},
	"close_ch3": {"pt": "Você guardou, e o mar devolveu.", "en": "You saved, and the sea gave back."},
	"opened_doors": {"pt": "Na última noite, a loja abriu as portas para todos.", "en": "On the last night, the shop opened its doors to everyone."},
	"kept_prices": {"pt": "Na última noite, você manteve os preços de sempre.", "en": "On the last night, you kept your usual prices."},
	"closed_up": {"pt": "Na última noite, você fechou e esperou a manhã.", "en": "On the last night, you closed up and waited for morning."},
}

# Nights. Choice effects (fx) are applied by Game.gd:
#   cash, trust            integer deltas
#   rel                    { villager: delta }
#   flags                  [flag, ...]
#   give_scarce: n         gives away up to n units of the night's scarce good
#   sell_scarce: n         sells up to n units of the scarce good at the normal price
#   sell_scarce_double: n  sells up to n units at double the normal price
#   take: { good: n }      removes goods (the choice has a matching "need")
#   take_any: { good: n }  removes n of the first good the shop has enough of
#   gain_scarce, gain_all  adds goods
# A choice may carry "alt": { "if": {...}, "fx": {...}, "result": {...} } used when its condition holds.
const NIGHTS := [
	{
		"id": "storm",
		"title": {"pt": "Tempestade", "en": "Storm"},
		"text": {
			"pt": "O mar fecha o céu antes do jantar. A vila inteira bate à porta atrás de {scarce}, e você não tem para todos.",
			"en": "The sea shuts the sky before supper. The whole village knocks on your door looking for {scarce}, and you can't cover everyone.",
		},
		"variants": [],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Vender a todos pelo dobro", "en": "Sell to everyone at double price"},
				"hint": {"pt": "Até 4 unidades de {scarce}. Rende moedas, e a vila repara.", "en": "Up to 4 units of {scarce}. Earns coins, and the village notices."},
				"fx": {"sell_scarce_double": 4, "trust": -2, "flags": ["gouged"]},
				"result": {"pt": "Você vende o que tem. As moedas pesam no bolso; os olhares, mais ainda.", "en": "You sell what you have. The coins are heavy in your pocket; the stares, heavier."},
			},
			{
				"id": "b",
				"label": {"pt": "Dividir o que tiver", "en": "Share what you have"},
				"hint": {"pt": "Dá até 4 unidades de {scarce}, de graça.", "en": "Give up to 4 units of {scarce}, free."},
				"fx": {"give_scarce": 4, "trust": 2, "rel": {"marta": 1}, "flags": ["shared_storm"]},
				"result": {"pt": "Ninguém sai com o bastante, mas ninguém sai sem nada. Marta deixa um pãozinho quente no balcão ao sair.", "en": "Nobody leaves with enough, but nobody leaves with nothing. Marta leaves a warm roll on the counter on her way out."},
			},
			{
				"id": "c",
				"label": {"pt": "Trancar a porta", "en": "Lock the door"},
				"hint": {"pt": "Guardar tudo para amanhã.", "en": "Keep everything for tomorrow."},
				"fx": {"trust": -1, "flags": ["locked_door"]},
				"result": {"pt": "As batidas duram mais que a chuva. Depois, só a chuva.", "en": "The knocking outlasts the rain. Afterwards, only the rain."},
			},
		],
	},
	{
		"id": "stranger",
		"title": {"pt": "Encomenda de madrugada", "en": "A knock after midnight"},
		"text": {
			"pt": "Depois da meia-noite, um estranho de capa encharcada pede 3 frascos de óleo e paga em moedas antigas. Não diz para quê.",
			"en": "After midnight, a stranger in a soaked cloak asks for 3 flasks of oil and pays in old coins. He doesn't say what for.",
		},
		"variants": [],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Vender os 3 frascos", "en": "Sell the 3 flasks"},
				"hint": {"pt": "+30 moedas. Precisa de 3 frascos de óleo.", "en": "+30 coins. Needs 3 flasks of oil."},
				"need": {"oil": 3},
				"fx": {"take": {"oil": 3}, "cash": 30, "flags": ["sold_stranger"]},
				"result": {"pt": "As moedas são pesadas e frias. A porta fecha; a capa some na chuva.", "en": "The coins are heavy and cold. The door shuts; the cloak vanishes into the rain."},
			},
			{
				"id": "b",
				"label": {"pt": "Recusar", "en": "Refuse"},
				"hint": {"pt": "Sem dar explicação.", "en": "No explanation given."},
				"fx": {"trust": 1, "flags": ["refused_stranger"]},
				"result": {"pt": "Ele não insiste. Só olha para o farol por um instante e vai embora.", "en": "He doesn't insist. He just looks at the lighthouse for a moment and leaves."},
			},
			{
				"id": "c",
				"label": {"pt": "Perguntar para quê", "en": "Ask what it's for"},
				"hint": {"pt": "Ele talvez fale. Ele talvez não compre.", "en": "He might talk. He might not buy."},
				"fx": {"flags": ["asked_stranger"]},
				"result": {"pt": "\"Para quem se perde\", diz ele, e sorri sem mostrar os dentes. Fala de luzes que não são de farol nenhum. Depois sai sem comprar.", "en": "\"For those who get lost,\" he says, smiling without showing his teeth. He speaks of lights that belong to no lighthouse. Then he leaves without buying."},
			},
		],
	},
	{
		"id": "secret",
		"title": {"pt": "O segredo do capitão", "en": "The captain's secret"},
		"text": {
			"pt": "Entre as encomendas, você encontra um bilhete: o Capitão Rui anda apagando o farol duas horas mais cedo para economizar óleo. Há navios que dependem dessa luz.",
			"en": "Among the orders, you find a note: Captain Rui has been putting out the lighthouse two hours early to save oil. Ships depend on that light.",
		},
		"variants": [],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Contar à vila", "en": "Tell the village"},
				"hint": {"pt": "Rui vai se sentir traído.", "en": "Rui will feel betrayed."},
				"fx": {"trust": 1, "rel": {"olavo": -2}, "flags": ["exposed_olavo"]},
				"result": {"pt": "Na manhã seguinte todos sabem. O capitão passa pela loja sem entrar.", "en": "By morning everyone knows. The captain walks past the shop without coming in."},
			},
			{
				"id": "b",
				"label": {"pt": "Guardar segredo", "en": "Keep it secret"},
				"hint": {"pt": "Rui vai agradecer.", "en": "Rui will be grateful."},
				"fx": {"rel": {"olavo": 1}, "flags": ["hid_olavo"]},
				"result": {"pt": "Você queima o bilhete no lampião. O segredo agora é seu.", "en": "You burn the note in the lamp. The secret is yours now."},
			},
			{
				"id": "c",
				"label": {"pt": "Levar 2 frascos de óleo ao capitão", "en": "Bring the captain 2 flasks of oil"},
				"hint": {"pt": "Resolve o problema na raiz. Precisa de 2 frascos de óleo.", "en": "Fixes the problem at its root. Needs 2 flasks of oil."},
				"need": {"oil": 2},
				"fx": {"take": {"oil": 2}, "trust": 1, "rel": {"olavo": 2}, "flags": ["helped_olavo"]},
				"result": {"pt": "Rui segura os frascos como se fossem de vidro fino. \"O farol não apaga mais cedo\", ele diz.", "en": "Rui holds the flasks as if they were fine glass. \"The lighthouse won't go out early anymore,\" he says."},
			},
		],
	},
	{
		"id": "fever",
		"title": {"pt": "Febre", "en": "Fever"},
		"text": {
			"pt": "Três crianças da vila estão com febre. A mãe de Tino bate à porta pedindo {scarce} e cobertores, e promete pagar quando puder.",
			"en": "Three children in the village have a fever. Tino's mother knocks at the door asking for {scarce} and blankets, promising to pay when she can.",
		},
		"variants": [],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Dar o que puder", "en": "Give what you can"},
				"hint": {"pt": "Até 3 unidades de {scarce}, de graça.", "en": "Up to 3 units of {scarce}, free."},
				"fx": {"give_scarce": 3, "trust": 2, "rel": {"tino": 2}, "flags": ["helped_fever"]},
				"result": {"pt": "Tino segura o embrulho com as duas mãos. \"Pode deixar que eu pago\", diz, sério demais para a idade.", "en": "Tino holds the bundle with both hands. \"I'll pay you back,\" he says, too serious for his age."},
			},
			{
				"id": "b",
				"label": {"pt": "Vender pelo preço justo", "en": "Sell at a fair price"},
				"hint": {"pt": "Até 3 unidades de {scarce}, sem favores e sem prejuízo.", "en": "Up to 3 units of {scarce}, no favors and no loss."},
				"fx": {"sell_scarce": 3, "flags": ["sold_fever"]},
				"result": {"pt": "A mãe de Tino conta cada moeda na palma da mão. Você registra a venda.", "en": "Tino's mother counts each coin in her palm. You write down the sale."},
			},
			{
				"id": "c",
				"label": {"pt": "Mandar procurar o médico da cidade", "en": "Send them to the town doctor"},
				"hint": {"pt": "Hoje nada se resolve.", "en": "Nothing gets solved tonight."},
				"fx": {"trust": -1, "rel": {"tino": -1}, "flags": ["sent_away"]},
				"result": {"pt": "O médico mora a um dia de distância. A mãe agradece, mas não sorri.", "en": "The doctor lives a day away. The mother thanks you, but doesn't smile."},
			},
		],
	},
	{
		"id": "wreck",
		"title": {"pt": "Naufrágio", "en": "Shipwreck"},
		"text": {
			"pt": "Ao amanhecer, caixas de um navio chegam à praia. Ninguém sabe de quem são.",
			"en": "At dawn, crates from a ship wash up on the beach. Nobody knows whose they are.",
		},
		"variants": [
			{"flag": "sold_stranger", "text": {"pt": "Você reconhece o óleo nas caixas: é do mesmo tipo que vendeu ao estranho de capa.", "en": "You recognise the oil in the crates: the same kind you sold the caped stranger."}},
			{"flag": "asked_stranger", "text": {"pt": "Você lembra do que o estranho disse sobre luzes que não são de farol nenhum.", "en": "You remember what the stranger said about lights that belong to no lighthouse."}},
			{"flag": "helped_olavo", "text": {"pt": "Rui está na praia, de olhos fundos. Ele manteve o farol aceso a noite inteira.", "en": "Rui is on the beach, eyes sunken. He kept the lighthouse lit all night."}},
		],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Recolher tudo para a loja", "en": "Gather it all for the shop"},
				"hint": {"pt": "+3 de cada item. A vila repara.", "en": "+3 of each item. The village notices."},
				"fx": {"gain_all": 3, "trust": -1, "flags": ["salvaged"]},
				"result": {"pt": "A despensa nunca esteve tão cheia. Nunca esteve tão silenciosa também.", "en": "The pantry has never been so full. It has never been so quiet, either."},
			},
			{
				"id": "b",
				"label": {"pt": "Avisar o capitão e devolver", "en": "Tell the captain and return it"},
				"hint": {"pt": "Alguém deve estar procurando.", "en": "Someone must be looking for it."},
				"fx": {"trust": 2, "rel": {"olavo": 1}, "flags": ["returned_cargo"]},
				"result": {"pt": "Rui anota tudo num caderno e agradece com um aceno curto.", "en": "Rui notes everything down in a book and thanks you with a short nod."},
			},
			{
				"id": "c",
				"label": {"pt": "Dividir entre os vizinhos", "en": "Share with the neighbours"},
				"hint": {"pt": "+1 de cada item para a loja; o resto vai para a vila.", "en": "+1 of each item for the shop; the rest goes to the village."},
				"fx": {"gain_all": 1, "trust": 1, "rel": {"marta": 1, "iris": 1}, "flags": ["shared_cargo"]},
				"result": {"pt": "Iris leva uma caixa nos braços como quem leva um bebê. Marta ri pela primeira vez em dias.", "en": "Iris carries a crate in her arms like a baby. Marta laughs for the first time in days."},
			},
		],
	},
	{
		"id": "dark",
		"title": {"pt": "O farol apagou", "en": "The lighthouse went out"},
		"text": {
			"pt": "Passa da meia-noite e o farol está apagado. Há barcos no mar.",
			"en": "It's past midnight and the lighthouse is dark. There are boats at sea.",
		},
		"variants": [
			{"flag": "hid_olavo", "text": {"pt": "Rui bate à porta, envergonhado. O óleo do farol acabou há dias, e você sabia.", "en": "Rui knocks, ashamed. The lighthouse oil ran out days ago, and you knew."}},
			{"flag": "exposed_olavo", "text": {"pt": "A vila culpa o capitão em voz alta. Ele não aparece.", "en": "The village blames the captain out loud. He doesn't show up."}},
			{"flag": "helped_olavo", "text": {"pt": "Rui aparece, exausto: \"O óleo que você me deu acabou. Não sabia a quem mais pedir.\"", "en": "Rui appears, exhausted: \"The oil you gave me ran out. I didn't know who else to ask.\""}},
		],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Acender lampiões na praia", "en": "Light lamps on the beach"},
				"hint": {"pt": "Gasta 3 frascos de óleo ou 3 velas.", "en": "Uses 3 flasks of oil or 3 candles."},
				"need_any": {"oil": 3, "candle": 3},
				"fx": {"take_any": {"oil": 3, "candle": 3}, "trust": 2, "flags": ["lit_beach"]},
				"result": {"pt": "Uma fileira de pontos amarelos cresce na areia. Um por um, os barcos voltam.", "en": "A row of yellow points grows on the sand. One by one, the boats return."},
			},
			{
				"id": "b",
				"label": {"pt": "Esperar na loja", "en": "Wait in the shop"},
				"hint": {"pt": "Não é problema seu.", "en": "It's not your problem."},
				"fx": {"trust": -2, "flags": ["waited"]},
				"result": {"pt": "A luz da sua janela é a única na costa. Ninguém agradece. Ninguém reclama. Ainda.", "en": "The light in your window is the only one on the coast. Nobody thanks you. Nobody complains. Yet."},
			},
			{
				"id": "c",
				"label": {"pt": "Chamar a vila inteira", "en": "Call the whole village"},
				"hint": {"pt": "Só funciona se a vila confiar em você (confiança 6 ou mais).", "en": "Only works if the village trusts you (trust 6 or more)."},
				"fx": {"trust": -1, "flags": ["nobody_came"]},
				"result": {"pt": "Você chama, e a noite responde só com vento. Ninguém vem.", "en": "You call out, and the night answers only with wind. Nobody comes."},
				"alt": {
					"if": {"trust_ge": 6},
					"fx": {"trust": 2, "rel": {"marta": 1, "olavo": 1, "iris": 1, "tino": 1, "nael": 1}, "flags": ["called_village"]},
					"result": {"pt": "Portas se abrem uma a uma. Em pouco tempo a praia está cheia de gente com lampiões.", "en": "Doors open one by one. Soon the beach is full of people with lanterns."},
				},
			},
		],
	},
	{
		"id": "long",
		"title": {"pt": "A noite longa", "en": "The long night"},
		"text": {
			"pt": "A névoa desce e a vila se reúne diante da loja. É a última noite da temporada.",
			"en": "Fog descends and the village gathers in front of the shop. It is the last night of the season.",
		},
		"variants": [],
		"choices": [
			{
				"id": "a",
				"label": {"pt": "Abrir as portas e acender o que tiver", "en": "Open the doors and light what you have"},
				"hint": {"pt": "Dá até 4 unidades de {scarce}.", "en": "Give up to 4 units of {scarce}."},
				"fx": {"give_scarce": 4, "trust": 2, "flags": ["opened_doors"]},
				"result": {"pt": "A loja nunca esteve tão cheia de gente. Ninguém compra nada, e é a melhor noite do ano.", "en": "The shop has never been so full of people. Nobody buys anything, and it is the best night of the year."},
			},
			{
				"id": "b",
				"label": {"pt": "Atender cada um pelo preço de sempre", "en": "Serve each one at the usual price"},
				"hint": {"pt": "Vende até 4 unidades de {scarce}.", "en": "Sell up to 4 units of {scarce}."},
				"fx": {"sell_scarce": 4, "flags": ["kept_prices"]},
				"result": {"pt": "Você vende a todos, com educação. O balcão faz o que deve fazer.", "en": "You sell to everyone, politely. The counter does what a counter should."},
			},
			{
				"id": "c",
				"label": {"pt": "Fechar e esperar a manhã", "en": "Close up and wait for morning"},
				"hint": {"pt": "Cada um por si.", "en": "Every man for himself."},
				"fx": {"trust": -2, "flags": ["closed_up"]},
				"result": {"pt": "Você apaga a lâmpada. Na parede, as vozes passam em fila e vão embora.", "en": "You put out the lamp. On the wall, the voices pass in a line and go away."},
			},
		],
	},
]

const ENDINGS := {
	"light": {
		"title": {"pt": "A luz da vila", "en": "The village light"},
		"text": {
			"pt": "A temporada termina, e a loja continua com as luzes acesas. Não é a loja mais rica da costa, mas é a que a vila escolhe quando o mar fecha o céu.",
			"en": "The season ends, and the shop keeps its lights on. It is not the richest shop on the coast, but it is the one the village chooses when the sea shuts the sky.",
		},
	},
	"dim": {
		"title": {"pt": "Luz fraca", "en": "A dim light"},
		"text": {
			"pt": "A loja resiste. A vila também. Ninguém está bem, ninguém está sozinho, e todos sabem quem abriu a porta e quem não abriu.",
			"en": "The shop holds on. So does the village. Nobody is well, nobody is alone, and everyone knows who opened the door and who didn't.",
		},
	},
	"alone": {
		"title": {"pt": "Cada um por si", "en": "Every man for himself"},
		"text": {
			"pt": "As contas fecham, e a vila não. A loja ainda tem moedas, mas a janela ficou escura há muito tempo.",
			"en": "The books balance, and the village doesn't. The shop still has coins, but the window went dark a long time ago.",
		},
	},
}

## The village works (T-011). Simulated villagers add VILLAGER_DAILY coins a day to the first unfinished work.
const VILLAGER_DAILY := 6
const QUAY_EXTRA_STOCK := 2
const BAKERY_BREAD_DISCOUNT := 0.1
const WORK_ORDER := ["quay", "bakery", "school", "lantern"]

## Decoration store (T-037, DEC-032). Same order and base prices as the `world` contract (DECOR_BASE).
## The price in coins is the base scaled by the day rate over the season's reference rate, rounded up.
const DECOR_BAND := 0.15   # the day rate moves at most 15% from the day before
const DECOR_SHARE := 0.5   # share of a price that goes to the village works (rounded down)
const DECOR := [
	{"id": "painting", "base": 20, "name": {"pt": "Quadro do farol", "en": "Lighthouse painting"}, "note": {"pt": "confiança +1, uma vez", "en": "trust +1, once"}},
	{"id": "clock", "base": 15, "name": {"pt": "Relógio de parede", "en": "Wall clock"}, "note": {"pt": "cofre rende +0,1 ponto ao dia", "en": "the vault yields +0.1 point a day"}},
	{"id": "fern", "base": 10, "name": {"pt": "Samambaia", "en": "Fern"}, "note": {"pt": "cofre a prazo rende +0,1 ponto ao dia", "en": "the term vault yields +0.1 point a day"}},
	{"id": "bottle", "base": 25, "name": {"pt": "Navio na garrafa", "en": "Ship in a bottle"}, "note": {"pt": "o fornecedor sobe 0,1 ponto a menos ao dia", "en": "the supplier rises 0.1 point less a day"}},
	{"id": "rug", "base": 15, "name": {"pt": "Tapete trançado", "en": "Braided rug"}, "note": {"pt": "taxa de saída da vaquinha 1 ponto menor", "en": "pot exit fee 1 point lower"}},
	{"id": "lights", "base": 30, "name": {"pt": "Luzinhas", "en": "String lights"}, "note": {"pt": "dividendo da vaquinha +0,5 ponto ao dia", "en": "the pot dividend is +0.5 point a day"}},
]
## Where each piece hangs in the shop scene (1920x1080 design space); the same numbers as assets/decor/layout.json.
## What each piece remembers (DEC-035: objects tell). Shown in the decoration store and, once owned, in the epilogue.
const DECOR_STORY := {
	"painting": {"pt": "O quadro do Caio mostra o farol que fica na cabeça de quem volta de noite.", "en": "Caio's painting shows the lighthouse that stays in the head of whoever comes back at night."},
	"clock": {"pt": "O relógio parou na hora em que o cais caiu. Era do antigo dono da loja.", "en": "The clock stopped at the hour the quay fell. It belonged to the shop's old owner."},
	"fern": {"pt": "A samambaia é uma muda da Dona Iris, tirada da janela dela.", "en": "The fern is a cutting from Dona Iris, taken from her window."},
	"bottle": {"pt": "O navio na garrafa é do Nael: ele jura que é uma miniatura do primeiro barco da família.", "en": "The ship in a bottle is Nael's: he swears it is a miniature of the family's first boat."},
	"rug": {"pt": "O tapete foi trançado com sacos de farinha da padaria da Marta.", "en": "The rug was braided from flour sacks from Marta's bakery."},
	"lights": {"pt": "As luzinhas são as que o Tino pendura na vitrine toda noite.", "en": "The string lights are the ones Tino hangs in the window every night."},
}

const DECOR_RECTS := {
	"painting": Rect2(312.9, 392.9, 205.0, 172.1),
	"clock": Rect2(1429.3, 433.6, 152.1, 152.1),
	"fern": Rect2(1433.6, 687.9, 187.1, 187.1),
	"bottle": Rect2(1245.7, 627.1, 174.3, 103.6),
	"rug": Rect2(729.3, 945.7, 465.0, 114.3),
	"lights": Rect2(588.6, 139.3, 707.9, 142.9),
}
## Every piece that can hang in the shop (the six to buy and the season-1 pack) and where (1920x1080 design space).
func piece_ids() -> Array:
	var out := []
	for d in DECOR:
		out.append(d["id"])
	for p in PACK_S1:
		out.append(p["id"])
	return out


func piece_rect(id: String) -> Rect2:
	if DECOR_RECTS.has(id):
		return DECOR_RECTS[id]
	for p in PACK_S1:
		if p["id"] == id:
			return p["rect"]
	return Rect2()


## Two different pieces overlap when their spots share more than a sliver (a few pixels of margin do not count).
func pieces_overlap(a: String, b: String) -> bool:
	if a == b:
		return false
	var x := piece_rect(a).intersection(piece_rect(b))
	return x.size.x > 4.0 and x.size.y > 4.0


## One small change per piece, on numbers the game already has. Each piece is bought once, so these cannot stack.
const DECOR_BONUS := {
	"painting": {"trust": 1},
	"clock": {"vault_rate": 0.001},
	"fern": {"term_rate": 0.001},
	"bottle": {"supplier_inflation": -0.001},
	"rug": {"pot_exit_fee": -0.01},
	"lights": {"pot_dividend": 0.005},
}
## The season-1 pack (DEC-042, T-054): four cosmetic pieces granted by the inauguration night, only to players of season 1.
## No price, no bonus, not known to the contract; kept in the profile file. The rects are provisional until the art
## stream sends the pictures (assets/decor/<id>.png); without a picture a small tag is drawn.
const PACK_S1 := [
	{"id": "pack_lanterns", "rect": Rect2(484.0, 108.0, 924.0, 127.0), "tag": "L",
		"name": {"pt": "Lanternas da inauguração", "en": "Inauguration lanterns"},
		"story": {"pt": "Penduradas tortas pelo Tino, acesas pela Marta.", "en": "Hung crooked by Tino, lit by Marta."}},
	{"id": "pack_mural", "rect": Rect2(1430.0, 384.0, 188.0, 164.0), "tag": "M",
		"name": {"pt": "Mural do entardecer", "en": "Dusk mural"},
		"story": {"pt": "Pintado pelo Caio na colina: a vila e o farol na hora em que tudo acende.", "en": "Painted by Caio on the hill: the village and the lighthouse at the hour everything lights up."}},
	{"id": "pack_banner", "rect": Rect2(320.0, 257.0, 134.0, 235.0), "tag": "P",
		"name": {"pt": "Pano dos barcos", "en": "Boat banner"},
		"story": {"pt": "Bordado pela Dona Iris, um ponto para cada barco que voltou.", "en": "Embroidered by Dona Iris, one stitch for every boat that came back."}},
	{"id": "pack_plaque", "rect": Rect2(297.0, 496.0, 121.0, 116.0), "tag": "T1",
		"name": {"pt": "Placa do farol", "en": "Lighthouse plaque"},
		"story": {"pt": "Capitão Rui mandou entalhar: a loja nasceu com a luz do farol.", "en": "Captain Rui had it carved: the shop was born with the lighthouse light."}},
	{"id": "pack_ledge", "rect": Rect2(1386.0, 570.0, 253.0, 134.0), "tag": "H",
		"name": {"pt": "Prateleira de honra", "en": "Honour ledge"},
		"story": {"pt": "O pão da Marta, a boia do Nael e a lamparina da loja, lado a lado.", "en": "Marta's bread, Nael's buoy and the shop lamp, side by side."}},
]
## Scenes (T-047, DEC-035). A scene is data. It opens by relationship, day, chapter, work or piece, is offered
## once, at most one a day, and never forced. Effects are limited to relationship and memory flags: a scene never
## changes the omen or a price (INV-01).
##   id, kind ("resident" | "visitor" | "work" | "close"), who (villager id or "narrator"),
##   when: {rel: {villager: min}, day: n (exactly), day_min: n, chapter: n, work: id, piece: id},
##   title {pt, en}, lines [{who, pt, en}], fx {rel: {villager: delta}, flags: [flag]}
## Resident arcs: three scenes each, opened by relationship 3, 4 and 5 (the scale is 0 to 5, start 2). Art: one picture
## per scene is planned; until it exists the scene shows the speaker's portrait (a declared placeholder).
const SCENES := [
	{
		"id": "marta_1", "kind": "resident", "who": "marta",
		"when": {"rel": {"marta": 3}},
		"title": {"pt": "A massa que não sobe", "en": "The dough that won't rise"},
		"lines": [
			{"who": "narrator", "pt": "A padaria está aberta, mas o cheiro é de forno frio. Marta mexe numa lata vazia em cima do balcão.", "en": "The bakery is open, but it smells of a cold oven. Marta stirs an empty tin on the counter."},
			{"who": "marta", "pt": "Era a minha massa-mãe. Estava comigo desde antes do cais cair.", "en": "That was my sourdough starter. It had been with me since before the quay fell."},
			{"who": "marta", "pt": "Hoje o pão sai sem alma. Todo mundo come e ninguém reclama, e isso é pior.", "en": "Today the bread comes out soulless. Everyone eats it and nobody complains, which is worse."},
			{"who": "narrator", "pt": "Ela passa o pano na lata, devagar, como quem alisa uma coberta.", "en": "She wipes the tin with a cloth, slowly, the way you smooth a blanket."},
			{"who": "marta", "pt": "Fique um pouco. A sua loja está vazia, a minha também. Já ajuda.", "en": "Stay a while. Your shop is empty, so is mine. That already helps."},
		],
		"fx": {"rel": {"marta": 1}, "flags": ["marta_starter_lost"]},
	},
	{
		"id": "marta_2", "kind": "resident", "who": "marta",
		"when": {"rel": {"marta": 4}},
		"title": {"pt": "Duas fornadas", "en": "Two batches"},
		"lines": [
			{"who": "narrator", "pt": "Marta aparece na porta com um cesto coberto por um pano e o ar de quem ensaiou o que vai dizer.", "en": "Marta turns up at the door with a basket under a cloth, looking like someone who rehearsed what she will say."},
			{"who": "marta", "pt": "Tenho forno e tenho farinha de ontem. O que não tenho é freguês que passe pela padaria.", "en": "I have an oven and yesterday's flour. What I don't have is customers who walk past the bakery."},
			{"who": "marta", "pt": "Deixe duas fornadas na sua prateleira. O preço é você quem diz. Eu só quero ver o pão saindo.", "en": "Leave two batches on your shelf. You set the price. I just want to see the bread leave."},
			{"who": "narrator", "pt": "O pão ainda está morno. O pano cheira a casca e a sal.", "en": "The bread is still warm. The cloth smells of crust and salt."},
			{"who": "marta", "pt": "Sem pressa. Se vender, vendeu. Se não vender, é só pão.", "en": "No hurry. If it sells, it sells. If it doesn't, it's only bread."},
		],
		"fx": {"rel": {"marta": 1}, "flags": ["marta_shelf"]},
	},
	{
		"id": "marta_3", "kind": "resident", "who": "marta",
		"when": {"rel": {"marta": 5}, "work": "bakery"},
		"title": {"pt": "O pote", "en": "The jar"},
		"lines": [
			{"who": "narrator", "pt": "A padaria reabre numa manhã que cheira a fermento e a tinta fresca.", "en": "The bakery reopens on a morning that smells of yeast and fresh paint."},
			{"who": "marta", "pt": "Olhe só quem acordou.", "en": "Look who woke up."},
			{"who": "narrator", "pt": "Ela ergue um pote de vidro com uma massa que já faz bolhas por conta própria.", "en": "She holds up a glass jar of dough that is already bubbling on its own."},
			{"who": "marta", "pt": "Não é a antiga, mas já tem vontade própria. Fica com você: quem guarda o pote lembra de alimentar.", "en": "It isn't the old one, but it has a mind of its own. Keep it: whoever keeps the jar remembers to feed it."},
			{"who": "narrator", "pt": "Você põe o pote ao lado da lamparina, onde o vidro pega a luz.", "en": "You put the jar by the lamp, where the glass catches the light."},
		],
		"fx": {"rel": {"marta": 1}, "flags": ["marta_jar"]},
	},
	{
		"id": "olavo_1", "kind": "resident", "who": "olavo",
		"when": {"rel": {"olavo": 3}},
		"title": {"pt": "O diário do farol", "en": "The lighthouse diary"},
		"lines": [
			{"who": "narrator", "pt": "O capitão deixa o diário aberto no balcão enquanto procura as moedas. Cada linha é uma hora, um vento, uma medida de óleo.", "en": "The captain leaves his diary open on the counter while he looks for coins. Each line is an hour, a wind, a measure of oil."},
			{"who": "olavo", "pt": "Não leia em voz alta. Os números são a única coisa que nunca me contrariou.", "en": "Don't read it aloud. Numbers are the only thing that has never argued with me."},
			{"who": "narrator", "pt": "As últimas páginas têm menos óleo a cada noite. A letra continua firme, como quem se recusa a tremer.", "en": "The last pages show less oil each night. The handwriting stays steady, like someone refusing to shake."},
			{"who": "olavo", "pt": "O farol é o último a acender e o primeiro que a vila esquece. Está bem assim.", "en": "The lighthouse is the last to be lit and the first the village forgets. That's fine."},
			{"who": "narrator", "pt": "Ele fecha o diário com a mão aberta, como quem tampa uma panela.", "en": "He closes the diary with an open hand, the way you put a lid on a pot."},
		],
		"fx": {"rel": {"olavo": 1}, "flags": ["rui_diary"]},
	},
	{
		"id": "olavo_2", "kind": "resident", "who": "olavo",
		"when": {"rel": {"olavo": 4}},
		"title": {"pt": "O barco que não voltou", "en": "The boat that never came back"},
		"lines": [
			{"who": "narrator", "pt": "Numa noite sem vento, o capitão se demora no balcão, sem pressa de ir.", "en": "On a windless night the captain lingers at the counter, in no hurry to leave."},
			{"who": "olavo", "pt": "Tinha um rapaz na tripulação do Aurora. O barco não voltou. A mãe dele ainda vem buscar óleo para a lamparina da janela.", "en": "There was a boy on the Aurora's crew. The boat never came back. His mother still comes for oil for the lamp in her window."},
			{"who": "olavo", "pt": "Esse óleo sou eu quem paga. Por isso o farol apaga duas horas mais cedo. Não é descuido: é conta.", "en": "I'm the one who pays for that oil. That's why the lighthouse goes dark two hours early. It isn't carelessness. It's arithmetic."},
			{"who": "narrator", "pt": "Ele não pede nada. Você anota o óleo dele no caderno e não escreve o motivo.", "en": "He asks for nothing. You write his oil in the notebook and don't write the reason."},
		],
		"fx": {"rel": {"olavo": 1}, "flags": ["rui_aurora"]},
	},
	{
		"id": "olavo_3", "kind": "resident", "who": "olavo",
		"when": {"rel": {"olavo": 5}, "work": "lantern"},
		"title": {"pt": "A segunda piscada", "en": "The second blink"},
		"lines": [
			{"who": "narrator", "pt": "Na noite em que a lanterna da vila acende, o capitão sobe a torre sem falar com ninguém.", "en": "The night the village lantern is lit, the captain climbs the tower without speaking to anyone."},
			{"who": "olavo", "pt": "Duas piscadas curtas. É o sinal de quem está bem e viu o outro.", "en": "Two short blinks. It's the signal of someone who is well and has seen the other."},
			{"who": "olavo", "pt": "Era o código do Aurora e do farol. Faz anos que ninguém responde.", "en": "It was the code between the Aurora and the lighthouse. For years nobody has answered."},
			{"who": "narrator", "pt": "Você ergue a lamparina da janela e acende duas vezes. Lá em cima, a luz responde.", "en": "You lift the lamp in your window and light it twice. Up in the tower, the light answers."},
			{"who": "olavo", "pt": "Agora o farol tem com quem conversar. Não conte a ninguém que eu disse.", "en": "Now the lighthouse has someone to talk to. Don't tell anyone I said so."},
		],
		"fx": {"rel": {"olavo": 1}, "flags": ["rui_blink"]},
	},
	{
		"id": "nael_1", "kind": "resident", "who": "nael",
		"when": {"rel": {"nael": 3}},
		"title": {"pt": "A maré não espera", "en": "The tide doesn't wait"},
		"lines": [
			{"who": "narrator", "pt": "Nael chega com as botas molhadas e deixa um rastro de água até o balcão.", "en": "Nael arrives in wet boots and leaves a trail of water up to the counter."},
			{"who": "nael", "pt": "A maré não espera ninguém. Eu já tentei pedir.", "en": "The tide waits for no one. I've tried asking."},
			{"who": "nael", "pt": "Pesca ruim, rede rasgada. O peixe foi para onde eu não alcanço.", "en": "Bad catch, torn net. The fish went where I can't reach."},
			{"who": "narrator", "pt": "Ele conta as moedas em pilhas de três, como quem conta ondas.", "en": "He counts his coins in piles of three, the way you count waves."},
			{"who": "nael", "pt": "Se um dia eu sumir da doca, olhe para o mar antes de olhar para a conta.", "en": "If I ever vanish from the dock, look at the sea before you look at the bill."},
		],
		"fx": {"rel": {"nael": 1}, "flags": ["nael_tide"]},
	},
	{
		"id": "nael_2", "kind": "resident", "who": "nael",
		"when": {"rel": {"nael": 4}},
		"title": {"pt": "A tainha enorme", "en": "The enormous mullet"},
		"lines": [
			{"who": "narrator", "pt": "Nael entra segurando algo comprido, embrulhado em jornal, com o orgulho de um garoto.", "en": "Nael walks in holding something long wrapped in newspaper, with a boy's pride."},
			{"who": "nael", "pt": "Uma tainha deste tamanho. A maior do ano. Ninguém acreditou, então vim mostrar a quem entende de balança.", "en": "A mullet this size. The biggest of the year. Nobody believed me, so I came to show someone who knows about scales."},
			{"who": "narrator", "pt": "Vocês pesam a tainha juntos. A balança, que anda teimosa, hoje acerta.", "en": "You weigh the mullet together. The scale, which has been stubborn, gets it right today."},
			{"who": "nael", "pt": "Não vendo, troco. Um favor por outro: quando o mar deixar, eu levo a sua mercadoria no meu barco.", "en": "I don't sell, I trade. One favour for another: when the sea allows, I'll carry your goods in my boat."},
		],
		"fx": {"rel": {"nael": 1}, "flags": ["nael_mullet"]},
	},
	{
		"id": "nael_3", "kind": "resident", "who": "nael",
		"when": {"rel": {"nael": 5}, "work": "quay"},
		"title": {"pt": "O primeiro peixe", "en": "The first fish"},
		"lines": [
			{"who": "narrator", "pt": "Quando o cais fica pronto, o barco do Nael é o primeiro a encostar. Ele desce devagar, para não estragar o momento.", "en": "When the quay is finished, Nael's boat is the first to dock. He steps down slowly, so as not to spoil the moment."},
			{"who": "nael", "pt": "Seis anos pulando de barco em pedra. Hoje eu desço andando.", "en": "Six years of jumping from boat to rock. Today I walk down."},
			{"who": "nael", "pt": "O primeiro peixe é de quem abriu a porta. Não discuta: já deixei na sua soleira.", "en": "The first fish belongs to whoever opened the door. Don't argue: I've already left it on your doorstep."},
			{"who": "narrator", "pt": "Na manhã seguinte o peixe está lá, ainda frio, com uma folha de bananeira por cima.", "en": "The next morning the fish is there, still cold, with a banana leaf on top."},
		],
		"fx": {"rel": {"nael": 1}, "flags": ["nael_first_fish"]},
	},
	{
		"id": "work_quay", "kind": "work", "who": "narrator",
		"when": {"work": "quay"},
		"title": {"pt": "O cais", "en": "The quay"},
		"lines": [
			{"who": "narrator", "pt": "De manhã cedo, as tábuas novas do cais ainda estão claras. Um barco encosta sem ninguém pular.", "en": "Early in the morning the new planks of the quay are still pale. A boat docks and nobody has to jump."},
			{"who": "nael", "pt": "Caixas de sal e de corda para a vila inteira. Pela primeira vez, ninguém molhou o pé.", "en": "Crates of salt and rope for the whole village. For the first time, nobody got a wet foot."},
			{"who": "narrator", "pt": "As crianças correm pelo cais só para sentir que ele não balança.", "en": "The children run along the quay just to feel that it doesn't sway."},
		],
		"fx": {"flags": ["quay_built_memory"]},
	},
	{
		"id": "work_bakery", "kind": "work", "who": "narrator",
		"when": {"work": "bakery"},
		"title": {"pt": "Cheiro de pão", "en": "The smell of bread"},
		"lines": [
			{"who": "narrator", "pt": "Antes de o sol subir, a rua inteira cheira a casca quente. Uma janela se abre, depois outra.", "en": "Before the sun is up the whole street smells of warm crust. One window opens, then another."},
			{"who": "narrator", "pt": "Na fila da porta da padaria, ninguém fala de preço. Falam do tempo, do filho, do barco.", "en": "In the line at the bakery door nobody talks about prices. They talk about the weather, a son, a boat."},
			{"who": "marta", "pt": "Guardei o primeiro pão para quem acreditou na obra. Não precisa pagar.", "en": "I kept the first loaf for whoever believed in the work. No need to pay."},
		],
		"fx": {"flags": ["bakery_built_memory"]},
	},
	{
		"id": "work_school", "kind": "work", "who": "narrator",
		"when": {"work": "school"},
		"title": {"pt": "O sino da escola", "en": "The school bell"},
		"lines": [
			{"who": "narrator", "pt": "Um sino pequeno, de latão, toca pela primeira vez às oito da manhã. A vila inteira levanta a cabeça.", "en": "A small brass bell rings for the first time at eight in the morning. The whole village looks up."},
			{"who": "tino", "pt": "Eu ouvi! É o meu bairro que toca!", "en": "I heard it! That's my neighbourhood ringing!"},
			{"who": "narrator", "pt": "Cadernos novos, lápis curtos e uma fila de crianças que finge não estar com pressa.", "en": "New notebooks, short pencils and a line of children pretending not to be in a hurry."},
		],
		"fx": {"flags": ["school_built_memory"]},
	},
	{
		"id": "work_lantern", "kind": "work", "who": "narrator",
		"when": {"work": "lantern"},
		"title": {"pt": "A lanterna acende", "en": "The lantern lights up"},
		"lines": [
			{"who": "narrator", "pt": "No fim da tarde, a lanterna da praça é acesa por todos juntos: um segura a escada, outro a chama, outro o fôlego.", "en": "At dusk the lantern in the square is lit by everyone together: one holds the ladder, one the flame, one their breath."},
			{"who": "narrator", "pt": "A luz faz uma poça dourada no chão. Por um instante, ninguém se lembra de que a noite pode ser comprida.", "en": "The light makes a golden pool on the ground. For a moment nobody remembers that the night can be long."},
			{"who": "narrator", "pt": "Lá no alto, o farol responde com uma piscada.", "en": "Up on the hill, the lighthouse answers with a blink."},
		],
		"fx": {"flags": ["lantern_built_memory"]},
	},
	{
		"id": "lena_letters", "kind": "visitor", "who": "narrator",
		"when": {"day": 3},
		"title": {"pt": "A moça das cartas", "en": "The woman with the letters"},
		"lines": [
			{"who": "narrator", "pt": "Uma moça de capa amarela amarra o barco no pilar torto e sobe com uma sacola de couro cheia de envelopes.", "en": "A young woman in a yellow coat ties her boat to the crooked pillar and climbs up with a leather bag full of envelopes."},
			{"who": "narrator", "pt": "Ela se apresenta como Lena, a carteira de barco. Entrega três cartas para a vila e pergunta se o armazém aceita deixar as respostas no balcão.", "en": "She introduces herself as Lena, the boat mail carrier. She hands over three letters for the village and asks whether the store will keep the replies on the counter."},
			{"who": "narrator", "pt": "Antes de ir, tira um envelope do fundo da sacola. “Este é do antigo faroleiro. Ele disse que você não precisa responder, só ler quando o mar estiver calmo.”", "en": "Before leaving she pulls an envelope from the bottom of her bag. “This one is from the old lighthouse keeper. He said you needn't answer, just read it when the sea is calm.”"},
			{"who": "narrator", "pt": "Você guarda a carta na gaveta do balcão, ao lado do caderno.", "en": "You put the letter in the counter drawer, next to the notebook."},
		],
		"fx": {"flags": ["lena_letters"]},
	},
	{
		"id": "caio_painter", "kind": "visitor", "who": "narrator",
		"when": {"day": 9},
		"title": {"pt": "O pintor do farol", "en": "The lighthouse painter"},
		"lines": [
			{"who": "narrator", "pt": "Um homem de cabelo desgrenhado e dedos manchados de azul se instala no morro com um cavalete, e fica lá a manhã inteira.", "en": "A man with untidy hair and blue-stained fingers sets up an easel on the hill and stays there all morning."},
			{"who": "narrator", "pt": "Caio pinta o farol três vezes e rasga duas. A terceira ele deixa secando contra a parede da loja.", "en": "Caio paints the lighthouse three times and tears up two. The third he leaves drying against the wall of the store."},
			{"who": "narrator", "pt": "“Não é o farol de hoje”, explica. “É o que fica na cabeça de quem volta de noite.”", "en": "“It isn't today's lighthouse,” he explains. “It's the one that stays in the head of whoever comes back at night.”"},
			{"who": "narrator", "pt": "Você oferece uma sopa quente. Ele aceita, e vai embora sem dizer o preço do quadro.", "en": "You offer a hot soup. He accepts, and leaves without naming a price for the painting."},
		],
		"fx": {"flags": ["caio_painter"]},
	},
	{
		"id": "helena_doctor", "kind": "visitor", "who": "narrator",
		"when": {"day": 12},
		"title": {"pt": "A médica a um dia de distância", "en": "The doctor a day away"},
		"lines": [
			{"who": "narrator", "pt": "A Dra. Helena chega ao fim da tarde, depois de um dia inteiro de caminhada, com a maleta escura e os sapatos empoeirados.", "en": "Dr. Helena arrives in the late afternoon after a whole day's walk, with a dark bag and dusty shoes."},
			{"who": "narrator", "pt": "Ela examina as crianças da vila uma a uma, sem pressa, e conversa com cada mãe na porta de casa.", "en": "She examines the village children one by one, unhurried, and talks to each mother at her door."},
			{"who": "narrator", "pt": "No fim, passa pelo armazém. “Se alguém tiver febre de novo, venham me buscar. Não esperem amanhecer.”", "en": "At the end she stops by the store. “If anyone has a fever again, come and fetch me. Don't wait for dawn.”"},
			{"who": "narrator", "pt": "Você anota o caminho da casa dela no caderno, para a próxima vez que a noite for longa.", "en": "You write down the way to her house in the notebook, for the next time the night is long."},
		],
		"fx": {"flags": ["helena_doctor"]},
	},
	{
		"id": "close_ch1", "kind": "close", "who": "narrator",
		"when": {"day": 7},
		"title": {"pt": "A primeira luz", "en": "The first light"},
		"lines": [
			{"who": "narrator", "pt": "Sete dias. Você abre o caderno e confere os números, mas acaba olhando para a janela.", "en": "Seven days. You open the notebook and check the numbers, but end up looking at the window."},
			{"who": "narrator", "pt": "Na lamparina em cima do balcão, a chama é pequena e firme. Você a leva até o parapeito e a deixa ali.", "en": "On the counter the lamp's flame is small and steady. You carry it to the sill and leave it there."},
			{"who": "narrator", "pt": "Lá em cima, no morro, o farol acende. Por um instante as duas luzes parecem a mesma.", "en": "Up on the hill the lighthouse lights. For an instant the two lights look like one."},
			{"who": "narrator", "pt": "A vila vira o rosto para a janela, como quem encontra uma porta aberta.", "en": "The village turns its face toward the window, like someone finding an open door."},
		],
		"fx": {"flags": ["first_light"]},
	},
	{
		"id": "iris_1", "kind": "resident", "who": "iris",
		"when": {"rel": {"iris": 3}},
		"title": {"pt": "O bordado de janela", "en": "The window embroidery"},
		"lines": [
			{"who": "narrator", "pt": "Dona Iris se senta no banquinho perto da janela e tira da bolsa um pano azul, preso a um bastidor de madeira.", "en": "Dona Iris sits on the stool by the window and takes a blue cloth from her bag, held in a wooden hoop."},
			{"who": "narrator", "pt": "Cada ponto branco é pequeno e firme. Entre um e outro, ela para, como se contasse alguma coisa.", "en": "Each white stitch is small and firm. Between one and the next she pauses, as if counting something."},
			{"who": "iris", "pt": "Não é enfeite. Eu só não consigo deixar de bordar.", "en": "It isn't decoration. I just can't stop embroidering."},
			{"who": "narrator", "pt": "Ela leva uma vela e deixa o pano sobre o balcão por um instante. Você vê letras, tão miúdas que parecem fios soltos.", "en": "She takes a candle and leaves the cloth on the counter for a moment. You see letters, so tiny they look like loose threads."},
		],
		"fx": {"rel": {"iris": 1}, "flags": ["iris_embroidery"]},
	},
	{
		"id": "iris_2", "kind": "resident", "who": "iris",
		"when": {"rel": {"iris": 4}},
		"title": {"pt": "Nome por nome", "en": "Name by name"},
		"lines": [
			{"who": "iris", "pt": "Você que vê o movimento da doca: lembra o nome dos barcos que passaram?", "en": "You who watch the dock: do you remember the names of the boats that came by?"},
			{"who": "narrator", "pt": "Você tenta. O Aurora, a Gaivota, o Dois Irmãos. Ela anota cada nome numa tira de papel, devagar, sem corrigir a ortografia que você inventa.", "en": "You try. The Aurora, the Gull, the Two Brothers. She writes each name on a strip of paper, slowly, without correcting the spelling you invent."},
			{"who": "iris", "pt": "Os que voltam eu bordo em branco. Os que não voltaram, em azul, para a cor não se perder no pano.", "en": "The ones that return I stitch in white. The ones that didn't, in blue, so the colour doesn't get lost in the cloth."},
			{"who": "narrator", "pt": "Ela agradece como quem recebe um favor muito maior do que a lista.", "en": "She thanks you like someone receiving a favour much bigger than the list."},
		],
		"fx": {"rel": {"iris": 1}, "flags": ["iris_names"]},
	},
	{
		"id": "iris_3", "kind": "resident", "who": "iris",
		"when": {"rel": {"iris": 5}},
		"title": {"pt": "A toalha", "en": "The cloth"},
		"lines": [
			{"who": "narrator", "pt": "Numa manhã sem vento, Dona Iris estende o pano na janela da loja, preso por dois pregos.", "en": "One windless morning Dona Iris hangs the cloth in the shop window, held by two nails."},
			{"who": "narrator", "pt": "Há nomes brancos, nomes azuis, e no canto de baixo, em letras maiores, uma linha nova: Armazém do Farol.", "en": "There are white names, blue names, and in the bottom corner, in larger letters, a new line: The Lighthouse Store."},
			{"who": "iris", "pt": "Os nomes precisavam de um endereço. Agora têm.", "en": "The names needed an address. Now they have one."},
			{"who": "narrator", "pt": "A luz da manhã atravessa o pano. Por um instante, os nomes azuis ficam quase brancos.", "en": "The morning light passes through the cloth. For a moment the blue names look almost white."},
		],
		"fx": {"rel": {"iris": 1}, "flags": ["iris_cloth"]},
	},
	{
		"id": "tino_1", "kind": "resident", "who": "tino",
		"when": {"rel": {"tino": 3}},
		"title": {"pt": "O farol visto daqui", "en": "The lighthouse seen from here"},
		"lines": [
			{"who": "narrator", "pt": "Tino entra sem pedir nada e para na frente da janela, com as mãos no peitoril.", "en": "Tino comes in asking for nothing and stops at the window, hands on the sill."},
			{"who": "tino", "pt": "Daqui ele é do tamanho do meu dedo. Mas eu nunca subi.", "en": "From here it's the size of my finger. But I've never climbed it."},
			{"who": "narrator", "pt": "Ele fecha um olho e cobre o farol com o polegar, como quem mede o céu.", "en": "He shuts one eye and covers the lighthouse with his thumb, as if measuring the sky."},
			{"who": "tino", "pt": "Quando eu for grande, quero ver de cima a loja. Para saber como ela parece.", "en": "When I'm grown I want to see the shop from up there. To know what it looks like."},
		],
		"fx": {"rel": {"tino": 1}, "flags": ["tino_window"]},
	},
	{
		"id": "tino_2", "kind": "resident", "who": "tino",
		"when": {"rel": {"tino": 4}},
		"title": {"pt": "A lata de moedas", "en": "The coin tin"},
		"lines": [
			{"who": "narrator", "pt": "Tino coloca uma lata de biscoitos amassada sobre o balcão e tira a tampa com as duas mãos.", "en": "Tino sets a dented biscuit tin on the counter and lifts the lid with both hands."},
			{"who": "tino", "pt": "São minhas. Juntei desde o ano passado. O que você faria com elas?", "en": "They're mine. I saved them since last year. What would you do with them?"},
			{"who": "narrator", "pt": "Você pensa. Ele espera, sem pressa, porque não quer uma resposta certa, só uma resposta de verdade.", "en": "You think. He waits, unhurried, because he wants no right answer, only a real one."},
			{"who": "tino", "pt": "Eu ainda não sei. Mas é bom saber que a lata está aqui.", "en": "I still don't know. But it's good to know the tin is here."},
		],
		"fx": {"rel": {"tino": 1}, "flags": ["tino_tin"]},
	},
	{
		"id": "tino_3", "kind": "resident", "who": "tino",
		"when": {"rel": {"tino": 5}, "work": "school"},
		"title": {"pt": "O caderno", "en": "The notebook"},
		"lines": [
			{"who": "narrator", "pt": "Depois do sino da escola, Tino passa pela loja com o caderno de capa dura debaixo do braço.", "en": "After the school bell, Tino stops by the store with a hard-covered notebook under his arm."},
			{"who": "tino", "pt": "A professora disse para ler em voz alta. Posso ler o seu? O do farol?", "en": "The teacher said to read aloud. May I read yours? The lighthouse one?"},
			{"who": "narrator", "pt": "Ele soletra as suas contas como se fossem uma história: o óleo, o pão, a noite da febre. Pula só o que não entende.", "en": "He spells out your sums as if they were a story: the oil, the bread, the night of the fever. He skips only what he doesn't understand."},
			{"who": "tino", "pt": "Está tudo escrito. Então foi de verdade.", "en": "It's all written down. So it really happened."},
		],
		"fx": {"rel": {"tino": 1}, "flags": ["tino_notebook"]},
	},
	{
		"id": "berenice_books", "kind": "visitor", "who": "narrator",
		"when": {"day": 8},
		"title": {"pt": "A contadora da cidade", "en": "The town accountant"},
		"lines": [
			{"who": "narrator", "pt": "Dona Berenice chega com uma pasta preta e um guarda-chuva fechado, mesmo sem nuvem.", "en": "Dona Berenice arrives with a black folder and a closed umbrella, though there isn't a cloud."},
			{"who": "narrator", "pt": "Ela pede para ver o caderno do farol, vira as páginas com a ponta do dedo e para numa linha que você nem lembrava de ter escrito.", "en": "She asks to see the lighthouse notebook, turns the pages with a fingertip and stops at a line you had forgotten writing."},
			{"who": "narrator", "pt": "“Contas bem-feitas contam uma história”, diz. “Estas contam a de alguém que ainda tem medo de gastar.”", "en": "“Well-kept books tell a story,” she says. “These tell the story of someone still afraid to spend.”"},
			{"who": "narrator", "pt": "Ela fecha a pasta, deseja boa semana e deixa o guarda-chuva encostado na porta. Volta em dois minutos para buscá-lo.", "en": "She closes the folder, wishes you a good week and leaves the umbrella against the door. She comes back for it two minutes later."},
		],
		"fx": {"flags": ["berenice_books"]},
	},
	{
		"id": "lena_letters_2", "kind": "visitor", "who": "narrator",
		"when": {"day": 10},
		"title": {"pt": "As respostas", "en": "The replies"},
		"lines": [
			{"who": "narrator", "pt": "Lena encosta o barco e sobe com a sacola mais leve do que da outra vez. Recolhe as respostas que ficaram no balcão, uma a uma.", "en": "Lena docks and climbs up with a lighter bag than last time. She collects the replies left on the counter, one by one."},
			{"who": "narrator", "pt": "“Metade da vila escreve para quem já se foi”, comenta. “Eu entrego mesmo assim. Alguém sempre lê.”", "en": "“Half the village writes to people who are gone,” she says. “I deliver them anyway. Someone always reads.”"},
			{"who": "narrator", "pt": "Ela olha para o envelope do antigo faroleiro, ainda fechado na gaveta, e não pergunta nada.", "en": "She glances at the old keeper's envelope, still closed in the drawer, and asks nothing."},
		],
		"fx": {"flags": ["lena_letters_2"]},
	},
	{
		"id": "broker_returns", "kind": "visitor", "who": "narrator",
		"when": {"day": 11},
		"title": {"pt": "A segunda oferta", "en": "The second offer"},
		"lines": [
			{"who": "narrator", "pt": "O Corretor da Maré aparece de novo, de chapéu na mão, sorrindo como quem lembra de uma piada antiga.", "en": "The Tide Broker turns up again, hat in hand, smiling like someone remembering an old joke."},
			{"who": "narrator", "pt": "“Desta vez é pequeno”, diz. “Um papel, uma assinatura. Você empresta as moedas hoje e na semana que vem elas voltam maiores. Sem risco nenhum.”", "en": "“This time it's small,” he says. “A paper, a signature. You lend the coins today and next week they come back bigger. No risk at all.”"},
			{"who": "narrator", "pt": "Você ouve até o fim. Ele guarda o papel na pasta sem insistir, como quem já sabe a resposta, e se despede cantarolando.", "en": "You listen to the end. He puts the paper back in his folder without pressing, like someone who already knows the answer, and leaves humming."},
		],
		"fx": {"flags": ["broker_returns"]},
	},
	{
		"id": "ruth_wreck", "kind": "visitor", "who": "narrator",
		"when": {"day": 13},
		"title": {"pt": "A sobrevivente", "en": "The survivor"},
		"lines": [
			{"who": "narrator", "pt": "Uma mulher de casaco emprestado pede um copo de água e espera no degrau da porta. Chama-se Ruth e esteve no navio da praia.", "en": "A woman in a borrowed coat asks for a glass of water and waits on the doorstep. Her name is Ruth and she was on the ship on the beach."},
			{"who": "narrator", "pt": "Ela não pergunta pela carga. Pergunta se alguém achou uma caixa de madeira pequena, com o fundo de latão.", "en": "She doesn't ask about the cargo. She asks whether anyone found a small wooden box with a brass bottom."},
			{"who": "narrator", "pt": "Você não achou. Ela assente devagar. “Tudo bem. Eu só queria saber se o mar tinha devolvido.”", "en": "You didn't. She nods slowly. “That's all right. I only wanted to know whether the sea had given it back.”"},
			{"who": "narrator", "pt": "Antes de ir, ela deixa uma moeda no balcão, pelo copo de água.", "en": "Before leaving she puts a coin on the counter for the glass of water."},
		],
		"fx": {"flags": ["ruth_wreck"]},
	},
	{
		"id": "lena_letters_3", "kind": "visitor", "who": "narrator",
		"when": {"day": 16},
		"title": {"pt": "A última sacola", "en": "The last bag"},
		"lines": [
			{"who": "narrator", "pt": "Lena chega ao fim da tarde, com a capa amarela molhada e a sacola quase vazia. Hoje só traz uma carta.", "en": "Lena arrives at dusk, her yellow coat wet and her bag nearly empty. Today she carries a single letter."},
			{"who": "narrator", "pt": "“É para a loja”, diz. “Quem escreveu pediu que eu esperasse você abrir antes de ir embora.”", "en": "“It's for the store,” she says. “Whoever wrote it asked me to wait until you opened it before I left.”"},
			{"who": "narrator", "pt": "Você abre. São duas linhas, na letra firme do antigo faroleiro: “Se a luz da loja está acesa, está tudo certo. Obrigado.”", "en": "You open it. Two lines in the old keeper's firm hand: “If the store's light is on, all is well. Thank you.”"},
			{"who": "narrator", "pt": "Lena sorri, ajeita a sacola nas costas e vai embora sem esperar resposta.", "en": "Lena smiles, shifts the bag on her back and leaves without waiting for a reply."},
		],
		"fx": {"flags": ["lena_letters_3"]},
	},
	{
		"id": "stranger_returns", "kind": "visitor", "who": "narrator",
		"when": {"day": 17},
		"title": {"pt": "Para quem se perde", "en": "For those who get lost"},
		"lines": [
			{"who": "narrator", "pt": "O estranho de capa chega sem chuva desta vez. Está seco, e parece mais novo.", "en": "The caped stranger comes without rain this time. He is dry, and looks younger."},
			{"who": "narrator", "pt": "“Eu coloco lamparinas nas pedras do baixio”, explica. “Uma por noite, para quem vem no escuro e não conhece o farol.”", "en": "“I put small lamps on the rocks of the shoal,” he explains. “One a night, for whoever comes in the dark and doesn't know the lighthouse.”"},
			{"who": "narrator", "pt": "“O óleo era para isso.” Ele aponta para o morro. “A luz de lá avisa onde está a costa. As minhas avisam onde estão as pedras.”", "en": "“The oil was for that.” He points to the hill. “The light up there says where the coast is. Mine say where the rocks are.”"},
			{"who": "narrator", "pt": "Ele deixa uma moeda antiga, pesada e fria, e sai antes que você devolva.", "en": "He leaves an old coin, heavy and cold, and goes before you can give it back."},
		],
		"fx": {"flags": ["stranger_returns"]},
	},
	{
		"id": "vidal_tourists", "kind": "visitor", "who": "narrator",
		"when": {"day": 19},
		"title": {"pt": "Os Vidal", "en": "The Vidals"},
		"lines": [
			{"who": "narrator", "pt": "Um casal de chapéus iguais desce do barco da manhã, com uma câmera e uma sacola de mapas dobrados.", "en": "A couple in matching hats steps off the morning boat, with a camera and a bag of folded maps."},
			{"who": "narrator", "pt": "“Soubemos da festa da luz!”, diz a mulher. “E de uma loja que fica aberta quando o mar fecha o céu.”", "en": "“We heard about the light festival!” the woman says. “And about a store that stays open when the sea closes the sky.”"},
			{"who": "narrator", "pt": "Perguntam o preço de tudo, riem de tudo e levam quase nada: uma caixa de fósforos, um biscoito e a certeza de que voltarão.", "en": "They ask the price of everything, laugh at everything and take almost nothing: a box of matches, a biscuit and the certainty that they'll be back."},
		],
		"fx": {"flags": ["vidal_tourists"]},
	},
	{
		"id": "close_ch2", "kind": "close", "who": "narrator",
		"when": {"day": 14},
		"title": {"pt": "O inverno chega", "en": "Winter comes"},
		"lines": [
			{"who": "narrator", "pt": "Catorze dias. O vento muda de lado numa tarde e traz um frio que ainda não tinha nome.", "en": "Fourteen days. One afternoon the wind changes sides and brings a cold that had no name yet."},
			{"who": "narrator", "pt": "Na vila, janelas se fecham mais cedo. Mas as luzes ficam acesas por mais tempo: a lanterna da praça, o farol, a lamparina da sua janela.", "en": "In the village, windows close earlier. But the lights stay on longer: the lantern in the square, the lighthouse, the lamp in your window."},
			{"who": "narrator", "pt": "Você conta as moedas e os pães, como sempre. Hoje, a conta cabe em menos páginas do que a lista de quem passou por aqui.", "en": "You count the coins and the loaves, as always. Today the count fits on fewer pages than the list of people who came by."},
		],
		"fx": {"flags": ["close_ch2"]},
	},
	{
		"id": "festival_light", "kind": "close", "who": "narrator",
		"when": {"day": 20},
		"title": {"pt": "A festa da luz", "en": "The light festival"},
		"lines": [
			{"who": "narrator", "pt": "Ao anoitecer, a vila sai de casa com lanternas de papel nas mãos. Ninguém combinou; todo mundo sabia.", "en": "At dusk the village comes out with paper lanterns in their hands. Nobody arranged it; everyone knew."},
			{"who": "narrator", "pt": "Marta traz pão quente, Nael traz peixe, Tino traz as luzinhas, Dona Iris traz o pano dos nomes. O Capitão Rui traz o óleo.", "en": "Marta brings warm bread, Nael brings fish, Tino brings the string lights, Dona Iris brings the cloth of names. Captain Rui brings the oil."},
			{"who": "narrator", "pt": "As lanternas sobem uma a uma. Lá no alto, o farol responde com duas piscadas curtas.", "en": "The lanterns rise one by one. Up on the hill the lighthouse answers with two short blinks."},
		],
		"fx": {"flags": ["festival_light"]},
	},
	{
		"id": "close_ch3", "kind": "close", "who": "narrator",
		"when": {"day": 21},
		"title": {"pt": "O que fica", "en": "What remains"},
		"lines": [
			{"who": "narrator", "pt": "Vinte e um dias. Você fecha o caderno e olha a loja devagar, como quem se despede de um lugar a que ainda vai voltar.", "en": "Twenty-one days. You close the notebook and look at the shop slowly, like someone saying goodbye to a place they will return to."},
			{"who": "narrator", "pt": "Na prateleira, no balcão, na janela: cada coisa tem uma história que não é sua, mas que agora passa por você.", "en": "On the shelf, on the counter, in the window: each thing has a story that isn't yours, but now passes through you."},
			{"who": "narrator", "pt": "O mar devolve, mas só a quem guardou. Você guardou.", "en": "The sea gives back, but only to those who saved. You saved."},
		],
		"fx": {"flags": ["close_ch3"]},
	},
	{
		"id": "inauguration", "kind": "close", "who": "narrator",
		"when": {"season": 1, "day": 2},
		"grant": "pack_s1",
		"title": {"pt": "A noite da inauguração", "en": "Inauguration night"},
		"lines": [
			{"who": "narrator", "pt": "Ao anoitecer, a porta da loja se abre sem que você a chame. Um a um, os moradores entram trazendo alguma coisa nas mãos.", "en": "At dusk the shop door opens without being called. One by one the villagers come in, each carrying something."},
			{"who": "marta", "pt": "Não é a padaria, mas hoje o cheiro de pão vai ser daqui. Trouxe a primeira fornada.", "en": "It is not the bakery, but tonight the smell of bread will be from here. I brought the first batch."},
			{"who": "olavo", "pt": "Em quarenta anos de farol, nunca vi uma loja inaugurada em vez de reaberta. Fica bem em você.", "en": "In forty years at the lighthouse I never saw a shop inaugurated instead of reopened. It suits you."},
			{"who": "iris", "pt": "Bordei duas bandeirolas com os nomes dos barcos que voltaram. Ainda faltam os que não voltaram.", "en": "I embroidered two pennants with the names of the boats that came back. The ones that did not are still missing."},
			{"who": "tino", "pt": "Eu pendurei tudo! Pode olhar, está torto, mas está pendurado!", "en": "I hung everything! Look, it is crooked, but it is hung!"},
			{"who": "nael", "pt": "Uma flor do cais velho, para a mesa. E uma lamparina: ela não apaga com vento, eu testei.", "en": "A flower from the old quay, for the table. And a lamp: it does not go out in the wind, I tested it."},
			{"who": "narrator", "pt": "Pela primeira vez desde a tempestade, a loja está cheia de gente e de luz. Ninguém diz quanto custa. Ninguém precisa.", "en": "For the first time since the storm the shop is full of people and light. Nobody says what it costs. Nobody needs to."},
			{"who": "narrator", "pt": "Eles deixam quatro peças de lembrança. Foi só nesta temporada que a vila inaugurou a loja com você.", "en": "They leave four pieces as a keepsake. It was only this season that the village opened the shop with you."},
		],
		"fx": {"flags": ["inauguration"]},
	},
]
## Order in which eligible scenes are offered: a visitor on its day, then a finished work, then a closing, then a resident.
const SCENE_KIND_ORDER := ["visitor", "work", "close", "resident"]

const WORKS := {
	"quay": {"cost": 30, "name": {"pt": "O cais", "en": "The quay"}, "effect": {"pt": "mais mercadoria rara no fornecedor", "en": "more of the scarce good at the supplier"}},
	"bakery": {"cost": 40, "name": {"pt": "A padaria", "en": "The bakery"}, "effect": {"pt": "pão 10% mais barato no fornecedor", "en": "bread 10% cheaper at the supplier"}},
	"school": {"cost": 50, "name": {"pt": "A escola", "en": "The school"}, "effect": {"pt": "confiança +1", "en": "trust +1"}},
	"lantern": {"cost": 60, "name": {"pt": "A lanterna", "en": "The lantern"}, "effect": {"pt": "abre o final \"A luz da vila\"", "en": "unlocks the \"The village light\" ending"}},
}

## Prologue "A carta do Farol" (T-020): five illustrated pages. Images carry no text; the words below are drawn by the UI.
const PROLOGUE_PAGES := [
	{
		"image": "res://assets/scenes/prologue_1.webp",
		"title": {"pt": "A carta", "en": "The letter"},
		"text": {
			"pt": "Chegou uma carta com selo de cera. Era do Olavo, o antigo faroleiro.\n\n\u201cFoi-se o cais, a padaria, a escola e a lanterna da vila. Fico em terra firme, com minha filha. O armazém do farol é seu. Anote tudo no Caderno: o mar devolve, mas só a quem guardou.\u201d\n\n— Olavo",
			"en": "A letter arrived, sealed with red wax. It was from Olavo, the old lighthouse keeper.\n\n\u201cThe quay, the bakery, the school and the village lantern are gone. I'm staying on dry land with my daughter. The lighthouse store is yours. Write everything down in the Notebook: the sea gives back, but only to those who saved.\u201d\n\n— Olavo",
		},
	},
	{
		"image": "res://assets/scenes/prologue_2.webp",
		"title": {"pt": "A vida de antes", "en": "Your old life"},
		"text": {
			"pt": "Todo dia você contava o dinheiro dos outros. O seu nunca durava até o fim do mês.",
			"en": "Every day you counted other people's money. Yours never lasted until the end of the month.",
		},
	},
	{
		"image": "res://assets/scenes/prologue_3.webp",
		"title": {"pt": "A decisão", "en": "The decision"},
		"text": {
			"pt": "Naquela noite você dobrou a carta e fechou a mala. Levou o que cabia nela: um suéter, uma lanterna, o caderno e poucas moedas.",
			"en": "That night you folded the letter and shut the suitcase. You took what fit inside: a sweater, a lantern, a notebook and a few coins.",
		},
	},
	{
		"image": "res://assets/scenes/prologue_4.webp",
		"title": {"pt": "A travessia", "en": "The crossing"},
		"text": {
			"pt": "O barqueiro parou longe da costa.\n\u201cCais já não tem\u201d, disse. \u201cPule com cuidado.\u201d",
			"en": "The boatman stopped well off the coast.\n\u201cThere's no quay anymore,\u201d he said. \u201cJump carefully.\u201d",
		},
	},
	{
		"image": "res://assets/scenes/prologue_5.webp",
		"title": {"pt": "A chegada", "en": "Arrival"},
		"text": {
			"pt": "Lá dentro, só o cheiro de sal e uma lanterna por acender. Hora de abrir o armazém.",
			"en": "Inside, only the smell of salt and a lantern waiting to be lit. Time to open the store.",
		},
	},
]

const PEERS := [
	{"pt": "Loja da Beira", "en": "Shoreline Store"},
	{"pt": "Armazém Norte", "en": "North Warehouse"},
	{"pt": "Cais Velho", "en": "Old Quay"},
]


## A store decoration (T-085): the quay market trades them next to the goods.
func is_piece(id: String) -> bool:
	return DECOR_BONUS.has(id)


func good_name(good: String, qty: int = 1) -> String:
	if is_piece(good):
		for d in DECOR:
			if d["id"] == good:
				return Loc.s(d["name"])
	var forms: Array = GOOD[good][Loc.lang]
	return forms[0] if qty == 1 else forms[1]


func good_qty(good: String, qty: int) -> String:
	if is_piece(good):
		return good_name(good)
	return "%d %s" % [qty, good_name(good, qty)]


func scarce_name(good: String) -> String:
	if not GOOD.has(good):   # the omen has not arrived yet
		return Loc.p("o que o mar ainda não disse", "what the sea has not said yet")
	return Loc.s(GOOD[good]["scarce"])


# ---------- finance: unexpected costs, concepts, Caderno do Farol ----------

## Unexpected costs charged at the end of the day (DEC-006). Liquidation sells stock at this share of the sell price.
const LIQUIDATION_SHARE := 0.5
const EXPENSES := {
	3: {"cost": 15, "title": {"pt": "O telhado do depósito cedeu", "en": "The storeroom roof gave way"}},
	5: {"cost": 20, "title": {"pt": "A balança quebrou", "en": "The scale broke"}},
}

## Free vault: compound interest per world day, no penalty (DEC-006). One world day stands for one month in the text.
const VAULT_RATE := 0.02

## Term vault: locked for TERM_DAYS world days at TERM_RATE a day (compound). Leaving early forfeits the yield to the village works.
const TERM_RATE := 0.035
const TERM_DAYS := 3

## Inflation per world day (DEC-006): what the supplier charges rises faster than what customers pay.
const SUPPLIER_INFLATION := 0.015
const CUSTOMER_INFLATION := 0.005

const CONCEPTS := {
	"reserve": {"pt": "Reserva de emergência", "en": "Emergency reserve"},
	"compound": {"pt": "Juros compostos", "en": "Compound interest"},
	"inflation": {"pt": "Inflação", "en": "Inflation"},
	"scam": {"pt": "Golpes e promessas fáceis", "en": "Scams and easy promises"},
	"liquidity": {"pt": "Liquidez", "en": "Liquidity"},
	"cooperation": {"pt": "Poupar em grupo", "en": "Saving together"},
	"margin": {"pt": "Margem e custo médio", "en": "Margin and average cost"},
	"planning": {"pt": "Planejar antes de gastar", "en": "Planning before spending"},
	"risk": {"pt": "Risco e retorno", "en": "Risk and return"},
}

## Three short lines each: what happened, the idea, one thing to try. Rates and time are compressed on purpose.
const NOTEBOOK := {
	"reserve_ok": {
		"concept": "reserve",
		"title": {"pt": "Caderno: o dinheiro guardado pagou o susto", "en": "Notebook: saved money paid for the scare"},
		"lines": {
			"pt": ["Você tinha moedas em caixa e pagou o imprevisto sem vender nada às pressas.",
				"Isso é uma reserva de emergência: dinheiro separado para o que não dá para prever.",
				"Para tentar: antes de gastar tudo no fornecedor, deixe um pouco de lado."],
			"en": ["You had coins on hand and paid the surprise without selling anything in a hurry.",
				"That is an emergency reserve: money set aside for what cannot be predicted.",
				"To try: before spending it all at the supplier, keep a little aside."],
		},
	},
	"reserve_short": {
		"concept": "reserve",
		"title": {"pt": "Caderno: vender com pressa custa caro", "en": "Notebook: selling in a hurry costs you"},
		"lines": {
			"pt": ["Faltou caixa e você vendeu estoque pela metade do preço para cobrir o imprevisto.",
				"Quando o dinheiro está preso em mercadoria, pagar depressa tem um custo: a liquidez.",
				"Para tentar: mantenha moedas em caixa antes dos dias em que costuma dar problema."],
			"en": ["You were short of cash and sold stock at half price to cover the surprise.",
				"When money is tied up in goods, paying quickly has a cost: liquidity.",
				"To try: keep coins on hand before the days when trouble tends to come."],
		},
	},
	"reserve_again_ok": {
		"concept": "reserve",
		"title": {"pt": "Caderno: de novo, e dessa vez estava pronto", "en": "Notebook: again, and this time you were ready"},
		"lines": {
			"pt": ["Outro imprevisto, e o caixa cobriu.", "Imprevistos voltam; a reserva é o que os torna pequenos.", "Para tentar: veja quanto de caixa você manteria se soubesse que vem outro."],
			"en": ["Another surprise, and the cash covered it.", "Surprises come back; a reserve is what makes them small.", "To try: see how much cash you would keep if you knew another was coming."],
		},
	},
	"reserve_again_short": {
		"concept": "reserve",
		"title": {"pt": "Caderno: o mesmo susto, o mesmo preço", "en": "Notebook: same scare, same price"},
		"lines": {
			"pt": ["Outro imprevisto e outra venda apressada.", "Repetir o erro mostra o padrão: sem reserva, o imprevisto sai mais caro.", "Para tentar: separe a reserva primeiro e compre mercadoria com o resto."],
			"en": ["Another surprise and another hurried sale.", "Repeating it shows the pattern: without a reserve, the surprise costs more.", "To try: set the reserve aside first and buy goods with the rest."],
		},
	},
}

const NOTEBOOK_VAULT := {
	"compound_first": {
		"concept": "compound",
		"title": {"pt": "Caderno: o cofre começou a render", "en": "Notebook: the vault started to earn"},
		"lines": {
			"pt": ["Você guardou moedas no cofre da vila, que paga 2% a cada dia do mundo.",
				"Juros compostos: o rendimento de hoje também rende amanhã. Aqui o tempo está comprimido, na vida real as taxas são bem menores.",
				"Para tentar: deixe o dinheiro lá alguns dias e compare no gráfico com o mesmo valor parado."],
			"en": ["You put coins in the village vault, which pays 2% every world day.",
				"Compound interest: today's earnings earn too tomorrow. Time is compressed here; real rates are much smaller.",
				"To try: leave the money there a few days and compare it on the chart with the same amount sitting idle."],
		},
	},
	"compound_end": {
		"concept": "compound",
		"title": {"pt": "Caderno: o tempo trabalhou por você", "en": "Notebook: time worked for you"},
		"lines": {
			"pt": ["Quem guardou cedo ganhou mais que quem guardou tarde, com o mesmo valor.",
				"Quanto mais cedo o dinheiro entra, mais vezes os juros rendem sobre juros.",
				"Para tentar: na próxima temporada, guarde no dia 1 e compare."],
			"en": ["Whoever saved early earned more than whoever saved late, with the same amount.",
				"The earlier the money goes in, the more times interest earns on interest.",
				"To try: next season, save on day 1 and compare."],
		},
	},
}

const NOTEBOOK_TERM := {
	"liquidity_first": {
		"concept": "liquidity",
		"title": {"pt": "Caderno: dinheiro preso rende mais", "en": "Notebook: locked money earns more"},
		"lines": {
			"pt": ["Você trancou moedas no cofre a prazo: 3 dias a 3,5% ao dia, contra 2% do cofre livre.",
				"Liquidez é a facilidade de transformar o dinheiro em moedas na mão sem perder valor. Quem aceita abrir mão dela costuma ganhar mais.",
				"Para tentar: só tranque o que você não vai precisar nos próximos 3 dias."],
			"en": ["You locked coins in the term vault: 3 days at 3.5% a day, against 2% for the free vault.",
				"Liquidity is how easily money becomes cash in hand without losing value. Those who give it up usually earn more.",
				"To try: only lock what you will not need in the next 3 days."],
		},
	},
	"liquidity_early": {
		"concept": "liquidity",
		"title": {"pt": "Caderno: sair antes custou o rendimento", "en": "Notebook: leaving early cost the yield"},
		"lines": {
			"pt": ["Você tirou o dinheiro antes do prazo: o principal ({back} moedas) voltou inteiro, mas {gave} moedas de rendimento foram para as obras da vila.",
				"Esse é o preço da liquidez: precisar do dinheiro antes da hora tira o ganho que o prazo prometia.",
				"Para tentar: deixe uma parte no cofre livre para imprevistos e tranque só o resto."],
			"en": ["You took the money out before the term: the principal ({back} coins) came back whole, but {gave} coins of yield went to the village works.",
				"That is the price of liquidity: needing money early removes the gain the term promised.",
				"To try: keep part in the free vault for surprises and lock only the rest."],
		},
	},
	"liquidity_matured": {
		"concept": "liquidity",
		"title": {"pt": "Caderno: a paciência foi paga", "en": "Notebook: patience paid"},
		"lines": {
			"pt": ["O prazo acabou e você recebeu {payout} moedas: o principal ({principal}) mais {gain} de rendimento.",
				"Esperar tem retorno quando você não precisa do dinheiro no meio do caminho.",
				"Para tentar: compare com o cofre livre, que rende menos mas libera a qualquer hora."],
			"en": ["The term ended and you received {payout} coins: the principal ({principal}) plus {gain} of yield.",
				"Waiting pays when you do not need the money in between.",
				"To try: compare with the free vault, which earns less but lets you out at any time."],
		},
	},
}

## Group pot "Vaquinha do farol" (T-013): coins locked in a work until the last day.
const POT_DIVIDEND := 0.02
const POT_EXIT_FEE := 0.2
## One player may lock at most this share of a work's cost, so the goal also depends on the villagers.
const POT_MAX_SHARE := 0.5

const NOTEBOOK_POT := {
	"coop_first": {
		"concept": "cooperation",
		"title": {"pt": "Caderno: a vaquinha do farol", "en": "Notebook: the lighthouse pot"},
		"lines": {
			"pt": ["Você colocou moedas numa obra da vila e elas ficam trancadas até o último dia.",
				"Poupar em grupo funciona quando todos esperam: se a meta for batida, cada um recebe seu dinheiro mais um dividendo.",
				"Para tentar: veja se os moradores sozinhos conseguiriam. Quem espera os outros pagarem sem contribuir está pegando carona."],
			"en": ["You put coins into a village work and they stay locked until the last day.",
				"Saving together works when everyone waits: if the goal is met, each person gets their money back plus a dividend.",
				"To try: see whether the villagers could do it alone. Waiting for others to pay without contributing is free riding."],
		},
	},
	"coop_met": {
		"concept": "cooperation",
		"title": {"pt": "Caderno: a meta foi batida", "en": "Notebook: the goal was met"},
		"lines": {
			"pt": ["A obra ficou pronta e você recebeu {payout} moedas: as suas {amount} mais {bonus} de dividendo.",
				"Quanto mais cedo você entrou, mais tempo o dinheiro ficou trabalhando e maior o dividendo.",
				"Para tentar: na próxima temporada entre mais cedo, ou convença mais gente, mesmo que simulada, a entrar."],
			"en": ["The work was finished and you received {payout} coins: your {amount} plus {bonus} of dividend.",
				"The earlier you joined, the longer the money worked and the bigger the dividend.",
				"To try: next season join earlier, or get more people, even simulated ones, to join."],
		},
	},
	"coop_missed": {
		"concept": "cooperation",
		"title": {"pt": "Caderno: a meta não foi batida", "en": "Notebook: the goal was missed"},
		"lines": {
			"pt": ["A obra não ficou pronta, então você recebeu só o seu dinheiro de volta, sem dividendo.",
				"Em grupo, o resultado depende dos outros: uma meta grande demais para o grupo não paga ninguém.",
				"Para tentar: escolha uma obra que o grupo consegue terminar, ou contribua com mais."],
			"en": ["The work was not finished, so you got only your money back, with no dividend.",
				"In a group, the result depends on the others: a goal too big for the group pays no one.",
				"To try: pick a work the group can finish, or contribute more."],
		},
	},
	"coop_early": {
		"concept": "cooperation",
		"title": {"pt": "Caderno: sair do grupo custou caro", "en": "Notebook: leaving the group was costly"},
		"lines": {
			"pt": ["Você saiu antes do fim e perdeu {fee} das {amount} moedas da sua parte ({pct}%), que foram para as obras da vila.",
				"Quem sai cedo enfraquece o grupo e paga por isso; quem fica fortalece a meta de todos.",
				"Para tentar: só entre com o que você consegue deixar parado até o último dia."],
			"en": ["You left before the end and lost {fee} of your {amount} coins ({pct}%), which went to the village works.",
				"Leaving early weakens the group and costs you; staying strengthens everyone's goal.",
				"To try: only join with what you can leave untouched until the last day."],
		},
	},
}

const NOTEBOOK_PLAN := {
	"planning_ok": {
		"concept": "planning",
		"title": {"pt": "Caderno: comprou só o que vendeu", "en": "Notebook: you bought only what you sold"},
		"lines": {
			"pt": ["A temporada acabou com quase nada parado na prateleira: o que você comprou virou venda.",
				"Planejar é comprar pensando na procura dos próximos dias, não só no preço de hoje.",
				"Para tentar: veja quanto cada cliente costuma pedir antes de encher o estoque."],
			"en": ["The season ended with almost nothing left on the shelf: what you bought became sales.",
				"Planning is buying with the next days' demand in mind, not just today's price.",
				"To try: see how much each customer usually asks for before filling the stock."],
		},
	},
	"planning_waste": {
		"concept": "planning",
		"title": {"pt": "Caderno: dinheiro parado na prateleira", "en": "Notebook: money sitting on the shelf"},
		"lines": {
			"pt": ["Sobrou bastante mercadoria no último dia: moedas que você gastou e não voltaram.",
				"Comprar demais prende dinheiro, e o que não sai da prateleira não paga o próximo imprevisto.",
				"Para tentar: compre menos e mais vezes, e deixe uma folga no caixa."],
			"en": ["A lot of goods were left on the last day: coins you spent that did not come back.",
				"Buying too much ties up money, and what does not leave the shelf does not pay the next surprise.",
				"To try: buy less, more often, and leave some room in your cash."],
		},
	},
}

const NOTEBOOK_RISK := {
	"risk_one": {
		"concept": "risk",
		"title": {"pt": "Caderno: um só lugar para o dinheiro", "en": "Notebook: one place for the money"},
		"lines": {
			"pt": ["Você usou um único jeito de guardar: cofre livre, cofre a prazo ou vaquinha.",
				"Cada um troca algo por retorno: o livre rende menos e libera, o prazo tranca, a vaquinha depende dos outros.",
				"Para tentar: divida o dinheiro entre dois jeitos e compare o que cada um rendeu."],
			"en": ["You used a single way to save: free vault, term vault or pot.",
				"Each trades something for return: the free one earns less and lets you out, the term locks, the pot depends on others.",
				"To try: split the money between two ways and compare what each earned."],
		},
	},
	"risk_spread": {
		"concept": "risk",
		"title": {"pt": "Caderno: dividir o risco", "en": "Notebook: spreading the risk"},
		"lines": {
			"pt": ["Você usou mais de um jeito de guardar, com prazos e riscos diferentes.",
				"Retorno maior costuma vir com algo em troca: dinheiro preso ou resultado que depende dos outros. Dividir protege de um único azar.",
				"Para tentar: veja qual dos jeitos rendeu mais e qual teve mais risco de não pagar."],
			"en": ["You used more than one way to save, with different terms and risks.",
				"A higher return usually comes with a trade-off: locked money or a result that depends on others. Spreading protects against a single piece of bad luck.",
				"To try: see which way earned the most and which had the most risk of not paying."],
		},
	},
}

const NOTEBOOK_INFLATION := {
	"inflation_first": {
		"concept": "inflation",
		"title": {"pt": "Caderno: as coisas custam um pouco mais", "en": "Notebook: things cost a little more"},
		"lines": {
			"pt": ["O fornecedor cobra mais a cada dia, e os clientes pagam só um pouco mais.",
				"Inflação: com o tempo, a mesma moeda compra menos. Veja o poder de compra no balanço.",
				"Para tentar: compare o que 100 moedas compravam no dia 1 com o que compram hoje."],
			"en": ["The supplier charges more each day, and customers pay only a little more.",
				"Inflation: over time the same coin buys less. See the purchasing power in the summary.",
				"To try: compare what 100 coins bought on day 1 with what they buy today."],
		},
	},
	"inflation_end": {
		"concept": "inflation",
		"title": {"pt": "Caderno: dinheiro parado perde força", "en": "Notebook: idle money loses strength"},
		"lines": {
			"pt": ["Em uma semana, o fornecedor ficou cerca de 9% mais caro; os clientes, 3%.",
				"Guardar sem render é perder poder de compra. O cofre de 2% ao dia vence a inflação do fornecedor, por pouco.",
				"Aqui o tempo é comprimido: na vida real a inflação é bem menor, mas o efeito se acumula."],
			"en": ["In one week the supplier got about 9% dearer; customers, 3%.",
				"Saving without earning loses purchasing power. The 2% a day vault beats supplier inflation, narrowly.",
				"Time is compressed here: real inflation is much smaller, but the effect accumulates."],
		},
	},
}

## The Tide Broker (day 4 afternoon). The stake is lost on day 6; there is never a payout.
const BROKER := {
	"day": 4, "loss_day": 6, "max_stake": 30,
	"name": {"pt": "O Corretor da Maré", "en": "The Tide Broker"},
	"offer": {
		"pt": "Um forasteiro de casaco novo para na porta: \"Dobro o seu dinheiro em 2 dias, garantido! A oferta é só para hoje, e é melhor ninguém saber. Me dê as moedas agora, em mãos.\"",
		"en": "A stranger in a brand-new coat stops at the door: \"I'll double your money in 2 days, guaranteed! The offer is for today only, and it's best nobody knows. Hand me the coins now, in cash.\"",
	},
	"flags": [
		{"pt": "Retorno enorme em pouquíssimo tempo (100% em 2 dias)", "en": "Huge return in almost no time (100% in 2 days)"},
		{"pt": "\"Garantido\": nenhum investimento de verdade garante lucro", "en": "\"Guaranteed\": no real investment guarantees a profit"},
		{"pt": "Urgência: \"só hoje\" para você não pensar", "en": "Urgency: \"today only\" so you do not think"},
		{"pt": "Segredo: \"ninguém precisa saber\", para ninguém te avisar", "en": "Secrecy: \"nobody needs to know\", so nobody warns you"},
		{"pt": "Desconhecido que pede dinheiro em mãos, sem registro", "en": "A stranger asking for cash in hand, with no record"},
	],
	"marta_warns": {
		"pt": "Marta cochicha: \"Esse sujeito esteve no cais ontem pedindo moedas. Eu não daria nada.\"",
		"en": "Marta whispers: \"That man was at the quay yesterday asking for coins. I wouldn't give him a thing.\"",
	},
}

const NOTEBOOK_SCAM := {
	"scam_flags": {
		"concept": "scam",
		"title": {"pt": "Caderno: cinco sinais de golpe", "en": "Notebook: five signs of a scam"},
		"lines": {
			"pt": ["O Corretor prometeu dobrar o dinheiro: retorno enorme, garantido, só hoje, em segredo, em mãos.",
				"Cada um desses sinais sozinho já é motivo para desconfiar; juntos, são o desenho clássico do golpe.",
				"Para tentar: diante de uma oferta assim, pare, pergunte a alguém de confiança e não decida no mesmo dia."],
			"en": ["The Broker promised to double your money: huge return, guaranteed, today only, secret, in cash.",
				"Any one of these signs is a reason to doubt; together they are the classic shape of a scam.",
				"To try: facing an offer like this, stop, ask someone you trust and do not decide the same day."],
		},
	},
	"scam_loss": {
		"concept": "scam",
		"title": {"pt": "Caderno: o dinheiro não voltou", "en": "Notebook: the money did not come back"},
		"lines": {
			"pt": ["O Corretor sumiu e as moedas foram com ele. Não há a quem reclamar.",
				"Quem cai não é bobo: golpes funcionam porque a pressa e o segredo impedem de checar.",
				"Para tentar: na próxima temporada, converse com a Marta antes de decidir."],
			"en": ["The Broker vanished and the coins went with him. There is nobody to complain to.",
				"Falling for it does not make you foolish: scams work because hurry and secrecy stop you from checking.",
				"To try: next season, talk to Marta before deciding."],
		},
	},
}

## Pricing and haggling (DEC-016).
const SCARCE_MARKET := 1.5
const NEGOTIATION_TRIES := 3
const REGISTER_MARGIN := 0.10   # the village bonus: how much more customers accept (T-097)
const ALMOST_MARGIN := 0.2
const TIP_MIN_RELATION := 3
const TIP_SHARE := 0.1

const NOTEBOOK_MARGIN := {
	"margin_first": {
		"concept": "margin",
		"title": {"pt": "Caderno: preço, custo e margem", "en": "Notebook: price, cost and margin"},
		"lines": {
			"pt": ["Você escolhe o preço de cada produto, e ele nunca fica abaixo do que lhe custou.",
				"Margem é a diferença entre o preço de venda e o custo médio. Preço alto vende menos; preço baixo vende fácil, mas deixa pouco.",
				"Para tentar: suba um produto um pouco acima do hábito e veja quem aceita."],
			"en": ["You pick the price of each product, and it never goes below what it cost you.",
				"Margin is the difference between the selling price and the average cost. A high price sells less; a low one sells easily but leaves little.",
				"To try: raise one product a little above habit and see who accepts."],
		},
	},
	"margin_tip": {
		"concept": "margin",
		"title": {"pt": "Caderno: a gorjeta de quem confia", "en": "Notebook: the tip from someone who trusts you"},
		"lines": {
			"pt": ["Um amigo pagou o preço e deixou uma gorjeta.",
				"Relação também é patrimônio: quem confia em você volta e paga melhor, mas ninguém paga acima do que o produto vale.",
				"Para tentar: faça um preço justo para quem você quer manter por perto."],
			"en": ["A friend paid the price and left a tip.",
				"A relationship is an asset too: people who trust you come back and treat you better, but nobody pays above what the product is worth.",
				"To try: give a fair price to someone you want to keep close."],
		},
	},
	"margin_end": {
		"concept": "margin",
		"title": {"pt": "Caderno: o que sobrou depois do custo", "en": "Notebook: what was left after cost"},
		"lines": {
			"pt": ["Uma semana de preços: vender barato demais enche a loja de clientes e esvazia o caixa.",
				"O lucro não está em vender muito, e sim no que sobra depois do custo médio e dos imprevistos.",
				"Para tentar: na próxima temporada, compare a margem dos seus quatro produtos antes de abrir."],
			"en": ["A week of prices: selling too cheap fills the shop with customers and empties the till.",
				"Profit is not in selling a lot, but in what is left after average cost and surprises.",
				"To try: next season, compare the margin of your four products before opening."],
		},
	},
}


## The old sailor who sells from the boat (T-027). Small talk while the player buys; flavor only, no effect on prices.
const SUPPLIER_NAME := {"pt": "Seu Tomás", "en": "Old Tom"}
const SUPPLIER_LINES := {
	"greet": [
		{"mood": "calm", "pt": "Bom dia, rapaz. A maré trouxe de tudo hoje, e o mar não pergunta o que você quer.", "en": "Morning, lad. The tide brought a bit of everything, and the sea never asks what you want."},
		{"mood": "smile", "pt": "Olha quem apareceu! Sente aí, o café ainda tá quente. Quer dizer, tava.", "en": "Look who turned up! Sit down, the coffee's still warm. Well, it was."},
		{"mood": "calm", "pt": "O farol piscou três vezes essa noite. Minha avó dizia que é sinal de pão fresco.", "en": "The lighthouse blinked three times last night. My grandmother said that means fresh bread."},
		{"mood": "grumpy", "pt": "Cedo demais pra negócio, tarde demais pra dormir. Fala logo o que precisa.", "en": "Too early for business, too late for sleep. Say what you need."},
	],
	"buy": [
		{"mood": "smile", "pt": "Boa escolha. Meu joelho prevê chuva pra quinta, mas isso é outra conversa.", "en": "Good pick. My knee says rain on Thursday, but that's another story."},
		{"mood": "calm", "pt": "Isso aí viajou mais que eu. E olha que eu viajei.", "en": "That's travelled more than I have. And I've travelled."},
		{"mood": "smile", "pt": "Já te contei do peixe que pesava mais que o barco? Não? Ainda bem.", "en": "Did I ever tell you about the fish heavier than the boat? No? Good."},
		{"mood": "calm", "pt": "Leva com cuidado. Caixa mal carregada é a mãe de todo prejuízo.", "en": "Carry it gently. A badly loaded crate is the mother of every loss."},
		{"mood": "smile", "pt": "Hum-hum. Seu avô comprava igualzinho. Devagar, olhando tudo.", "en": "Hm-hm. Your grandfather bought just like that. Slowly, looking at everything."},
	],
	"buy_scarce": [
		{"mood": "grumpy", "pt": "Ah, esse aí tá em falta, e todo mundo vem rastejando atrás. Preço do mar, rapaz.", "en": "Ah, that one's scarce, and everybody comes crawling for it. Sea prices, lad."},
		{"mood": "calm", "pt": "Quando falta, o preço sobe. Não fui eu que inventei, foi a maré.", "en": "When it runs short, the price climbs. I didn't invent it, the tide did."},
		{"mood": "smile", "pt": "Tem faro pra negócio, hein? Os outros só descobrem quando a prateleira esvazia.", "en": "You've a nose for it, eh? The others only find out when the shelf is empty."},
	],
	"broke": [
		{"mood": "calm", "pt": "Bolso vazio não é vergonha. Volta amanhã, o barco não vai a lugar nenhum.", "en": "An empty pocket is no shame. Come back tomorrow, the boat's going nowhere."},
		{"mood": "grumpy", "pt": "Sem moeda não tem conversa, mas tem café. Vai por mim.", "en": "No coin, no deal, but there's coffee. Trust me."},
		{"mood": "smile", "pt": "Guarde o resto pro dia ruim. Sempre vem um, e geralmente de manhã.", "en": "Save the rest for a bad day. One always comes, usually in the morning."},
	],
	"empty": [
		{"mood": "grumpy", "pt": "Vendi o que tinha. O resto o mar ainda não devolveu.", "en": "I've sold what I had. The sea hasn't given back the rest."},
		{"mood": "calm", "pt": "Acabou por hoje. Amanhã o barco volta mais cheio, se Deus e o vento quiserem.", "en": "That's all for today. Tomorrow the boat returns fuller, if God and the wind allow."},
		{"mood": "smile", "pt": "Barco vazio, bolso cheio. Pra mim tá bom.", "en": "Empty boat, full pocket. Suits me fine."},
	],
	"bye": [
		{"mood": "smile", "pt": "Vai com o vento. E manda lembranças à dona Marta, se ela ainda me deve um favor.", "en": "Go with the wind. And give my regards to Mrs. Marta, if she still owes me a favor."},
		{"mood": "calm", "pt": "Até a próxima. Eu fico por aqui, falando com as cordas.", "en": "Until next time. I'll be here, talking to the ropes."},
		{"mood": "grumpy", "pt": "Hmpf. Volta quando precisar. Ou quando o café acabar.", "en": "Hmpf. Come back when you need to. Or when the coffee runs out."},
	],
}


## The master builder who runs the village works (T-028). Same idea as the sailor: small talk, flavor only.
const BUILDER_NAME := {"pt": "Mestra Ilda", "en": "Foreman Ilda"}
const BUILDER_LINES := {
	"greet": [
		{"mood": "calm", "pt": "Bom dia. Pedra, tábua e paciência: é disso que uma vila é feita.", "en": "Morning. Stone, plank and patience: that's what a village is made of."},
		{"mood": "smile", "pt": "Olha só, o dono do armazém! Cuidado onde pisa, o chão aqui ainda não decidiu o que quer ser.", "en": "Well, the shopkeeper! Mind your step, the ground here hasn't decided what it wants to be yet."},
		{"mood": "worried", "pt": "O inverno não espera obra pronta. Cada moeda aqui é uma tábua a menos de vento.", "en": "Winter won't wait for a finished job. Every coin here is one plank less wind."},
		{"mood": "calm", "pt": "O sino da escola caiu no chão e ninguém teve coragem de levantar. Eu levanto, quando tiver teto.", "en": "The school bell fell on the ground and nobody had the heart to lift it. I will, once it has a roof."},
	],
	"donate": [
		{"mood": "smile", "pt": "Isso vira prego, e prego vira parede. Obrigada.", "en": "That turns into nails, and nails turn into walls. Thank you."},
		{"mood": "calm", "pt": "Anotado no caderno da obra. Pode conferir, não escondo nada.", "en": "Written in the works ledger. Check it, I hide nothing."},
		{"mood": "smile", "pt": "Meu pai dizia: quem põe a primeira pedra volta pra ver a última.", "en": "My father said: whoever lays the first stone comes back to see the last."},
		{"mood": "calm", "pt": "Pouco a pouco. A maré também faz assim e leva um cais inteiro.", "en": "Bit by bit. The tide does it that way too, and it takes a whole quay."},
	],
	"pot": [
		{"mood": "calm", "pt": "Vaquinha trancada até o fim da semana. Eu guardo o recibo na gaveta que range.", "en": "Pot locked until the end of the week. I keep the receipt in the drawer that squeaks."},
		{"mood": "smile", "pt": "Gente que espera costuma ser a primeira a ver a lanterna acender.", "en": "People who wait are usually the first to see the lantern light up."},
		{"mood": "worried", "pt": "Se a meta não bater, o dinheiro volta, mas a obra para. Reze pro vizinho também contribuir.", "en": "If the goal isn't met the money comes back, but the work stops. Pray the neighbors chip in too."},
	],
	"built": [
		{"mood": "smile", "pt": "Pronta! Vem ver. Dá até vontade de chorar, mas tem serragem no olho.", "en": "Finished! Come and see. I could cry, but there's sawdust in my eye."},
		{"mood": "smile", "pt": "Mais uma de pé. A vila respira diferente quando tem telhado.", "en": "One more standing. The village breathes differently with a roof."},
		{"mood": "calm", "pt": "Acabou esta. Falta o resto, mas hoje a gente toma café em pé e olha.", "en": "That one's done. The rest is still to do, but today we drink coffee standing up and look."},
	],
	"broke": [
		{"mood": "worried", "pt": "Sem moeda não tem mal. Fica de olho: obra não foge, só demora.", "en": "No coin, no harm. Keep an eye out: a job doesn't run away, it just takes time."},
		{"mood": "calm", "pt": "Guarda pro armazém. Uma vila sem loja também não se sustenta.", "en": "Keep it for the shop. A village without a store doesn't stand either."},
		{"mood": "worried", "pt": "Hoje não dá, eu sei. Volta amanhã e eu te mostro o que mudou.", "en": "Not today, I know. Come back tomorrow and I'll show you what's changed."},
	],
	"done": [
		{"mood": "smile", "pt": "Tudo de pé, a lanterna acesa. Nunca pensei que eu fosse ficar sem o que fazer.", "en": "Everything standing, the lantern lit. I never thought I'd run out of things to do."},
		{"mood": "smile", "pt": "Acabamos. Agora é só cuidar. E cuidar dá mais trabalho que construir.", "en": "We're done. Now it's just upkeep. And upkeep is harder than building."},
		{"mood": "calm", "pt": "Obra entregue. Se quiser, eu faço uma prateleira nova pro seu armazém.", "en": "Job delivered. If you like, I'll make a new shelf for your shop."},
	],
	"bye": [
		{"mood": "calm", "pt": "Vai lá. Eu fico ouvindo a obra, ela tem muito a dizer.", "en": "Off you go. I'll stay and listen to the site, it has a lot to say."},
		{"mood": "smile", "pt": "Até logo. Traz café, se passar pela padaria.", "en": "See you. Bring coffee if you pass the bakery."},
		{"mood": "worried", "pt": "Cuidado no caminho. E não pise nas tábuas novas, ainda estão pensando.", "en": "Mind the way. And don't step on the new planks, they're still thinking."},
	],
}


func _pick_line(table: Dictionary, kind: String, n: int, day: int) -> Dictionary:
	var arr: Array = table.get(kind, table["greet"])
	return arr[(maxi(day, 0) * 3 + maxi(n, 0)) % arr.size()]


## The sailor's line for a situation. `n` counts the lines already shown this visit and `day` is the game day, so
## the pick is deterministic (no randomness) and a new line comes up each time.
func supplier_line(kind: String, n: int, day: int) -> Dictionary:
	return _pick_line(SUPPLIER_LINES, kind, n, day)


func builder_line(kind: String, n: int, day: int) -> Dictionary:
	return _pick_line(BUILDER_LINES, kind, n, day)


## The keeper of the village vaults (T-029). Small talk only; it never changes a rate or a rule.
const KEEPER_NAME := {"pt": "Seu Aurélio", "en": "Mr. Aurelio"}
const KEEPER_LINES := {
	"greet": [
		{"mood": "calm", "pt": "Boa manhã. Aqui o dinheiro dorme tranquilo, e eu também.", "en": "Good morning. Here money sleeps soundly, and so do I."},
		{"mood": "calm", "pt": "As chaves são três e eu conto todas, todo dia. Pode perguntar.", "en": "There are three keys and I count them all, every day. Go ahead and ask."},
		{"mood": "smile", "pt": "Ah, o dono do armazém. Venha, o cofre não morde. Só prende.", "en": "Ah, the shopkeeper. Come in, the vault doesn't bite. It only holds."},
		{"mood": "stern", "pt": "Ordem, paciência e contas em dia. Meu lema, embora ninguém pergunte.", "en": "Order, patience and tidy accounts. My motto, though nobody asks."},
	],
	"save": [
		{"mood": "smile", "pt": "Guardado. Pode confiar: eu anoto até a poeira que entra.", "en": "Stored. Rest easy: I note down even the dust that comes in."},
		{"mood": "calm", "pt": "Dois por cento ao dia, sem multa. O tempo trabalha, o senhor descansa.", "en": "Two percent a day, no penalty. Time does the work, you rest."},
		{"mood": "smile", "pt": "Moeda parada rende pouco, moeda guardada rende devagar. É outra coisa.", "en": "A coin lying around earns little, a coin kept earns slowly. It's different."},
	],
	"take": [
		{"mood": "calm", "pt": "Aqui está, tudo o que era seu. O cofre nunca retém o que não deve.", "en": "Here it is, everything that was yours. The vault never keeps what it shouldn't."},
		{"mood": "stern", "pt": "Tirou tudo? Espero que seja para algo bom. Eu só anoto, não julgo.", "en": "Took it all? I hope it's for something good. I only write it down, I don't judge."},
		{"mood": "calm", "pt": "Retirada feita. A porta fica aberta para quando voltar.", "en": "Withdrawal made. The door stays open for when you return."},
	],
	"lock": [
		{"mood": "calm", "pt": "Trancada pelo prazo inteiro. Sair antes custa o rendimento, que vai para as obras.", "en": "Locked for the full term. Leaving early costs the yield, which goes to the works."},
		{"mood": "smile", "pt": "Bom prazo. Quem sabe esperar costuma colher em dobro. Quase.", "en": "A good term. Those who know how to wait tend to reap double. Almost."},
		{"mood": "stern", "pt": "O relógio é o único que manda aqui. Eu só giro a chave.", "en": "The clock is the only one in charge here. I just turn the key."},
	],
	"early": [
		{"mood": "stern", "pt": "Antes do prazo... devolvo o principal. O rendimento vai para a obra da vila, regra é regra.", "en": "Before the term... I return the principal. The yield goes to the village works, a rule is a rule."},
		{"mood": "calm", "pt": "Aconteceu. Ao menos a obra ganhou uma tábua.", "en": "It happens. At least the works gained a plank."},
		{"mood": "stern", "pt": "Pressa custa caro, mas não o principal. Esse eu protejo.", "en": "Haste is costly, but not the principal. That I protect."},
	],
	"broke": [
		{"mood": "calm", "pt": "Sem moedas hoje? Não faz mal. O cofre espera, ele tem tempo de sobra.", "en": "No coins today? No matter. The vault waits, it has time to spare."},
		{"mood": "stern", "pt": "Primeiro venda, depois guarde. Nessa ordem.", "en": "First sell, then save. In that order."},
		{"mood": "calm", "pt": "Volte quando a loja tiver rendido. Eu não saio daqui.", "en": "Come back when the shop has paid. I'm not going anywhere."},
	],
	"bye": [
		{"mood": "calm", "pt": "Até amanhã. As chaves ficam comigo.", "en": "Until tomorrow. The keys stay with me."},
		{"mood": "smile", "pt": "Boa venda hoje. E cuidado com a escada, ela range.", "en": "Good sales today. And mind the ladder, it creaks."},
		{"mood": "stern", "pt": "Passe bem. Se esquecer algo, eu guardo, mas anoto.", "en": "Farewell. If you forget anything, I'll keep it, but I'll note it."},
	],
}


func keeper_line(kind: String, n: int, day: int) -> Dictionary:
	return _pick_line(KEEPER_LINES, kind, n, day)
