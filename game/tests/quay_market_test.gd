extends SceneTree
## T-068: the quay market between players. The page is played by this test: it answers what the chain would answer.
## Run: godot --headless --path game --script res://tests/quay_market_test.gd
var failures := 0
var checks := 0
var chain
var game
var QM
var content

func check(c: bool, m: String) -> void:
	checks += 1
	if not c:
		failures += 1
		printerr("FAIL: ", m)

const ME := "GME000000000000000000000000000000000000000000000000000ME"
const OTHER := "GOTHER0000000000000000000000000000000000000000000000OTHER"

func offer(id: String, side: int, good: int, qty: int, unit: int, status: int = 0, taker: String = "", poster: String = OTHER, expires: int = 1000) -> Dictionary:
	return {"id": id, "poster": poster, "side": side, "good": good, "qty": qty, "unit": unit, "expires": expires, "status": status, "taker": taker}

## What the page would report: the open book, the watched offers, the outcome of each write.
func page(book: Array, watched: Dictionary = {}, results: Dictionary = {}, ledger: int = 100) -> void:
	chain.web = {"player": ME, "market": {"enabled": true, "ledger": ledger, "book": book, "watched": watched, "results": results, "error": ""}}

func total_cash() -> int:
	return int(game.s["cash"])

func _initialize() -> void:
	content = root.get_node("Content")
	QM = load("res://scripts/quay_market.gd")
	game = root.get_node("Game")
	chain = root.get_node("Chain")
	game.save_path = "user://test_save_quay.json"
	game.profile_path = "user://test_profile_quay.cfg"
	game.reset(5)
	game.s["phase"] = "afternoon"
	chain.backend = "testnet"
	game.s["cash"] = 100
	game._stock_in("bread", 5, 15.0)   # 5 breads at 3 coins each
	var bread: int = content.CATALOGUE.find("bread")
	var rope: int = content.CATALOGUE.find("rope")

	# ---- INV-13: with no real offers the villagers are all still there, and the market is just empty ----
	game.s["market"] = game._make_market()
	page([])
	check(QM.offers(0).is_empty() and QM.offers(1).is_empty(), "no real offers: the lists are empty")
	check(game.s["market"].size() == 3, "the three simulated villager offers are still there")
	chain.backend = "local"
	check(not chain.market_enabled() and QM.why_not_post(0, "bread", 1, 3) == "offline", "off the testnet the player cannot post")
	chain.backend = "testnet"

	# ---- reading the book: own offers and closed ones are not takeable; best first ----
	page([offer("1", 0, bread, 2, 4), offer("2", 0, bread, 2, 3), offer("3", 1, bread, 1, 9), offer("4", 1, bread, 1, 7),
		offer("5", 0, bread, 1, 1, 0, "", ME), offer("6", 0, bread, 1, 1, 1, OTHER), offer("7", 0, bread, 1, 1, 0, "", OTHER, 90), offer("8", 0, 99, 1, 1)])
	var sells: Array = QM.offers(0)
	var wants: Array = QM.offers(1)
	check(sells.size() == 2 and sells[0]["id"] == "2", "sells: only open offers of others, cheapest first (%d)" % sells.size())
	check(wants.size() == 2 and wants[0]["id"] == "3", "wants: highest price first")
	check(QM.is_mine(offer("x", 0, 0, 1, 1, 0, "", ME)) and not QM.is_mine(sells[0]), "own offers are recognised")

	# ---- accepting an offer to sell: coins are held at once, goods arrive only when the chain says so ----
	var o2: Dictionary = sells[0]
	check(QM.can_accept(o2), "enough coins: can accept")
	game.s["cash"] = 5
	check(not QM.can_accept(o2), "not enough coins (6 needed): cannot accept")
	game.s["cash"] = 100
	var bread_before: int = game.s["stock"]["bread"]
	check(QM.accept(o2), "accepting works")
	check(game.s["cash"] == 94 and game.s["stock"]["bread"] == bread_before, "the 6 coins are held, no goods yet")
	check(QM.offers(0).size() == 1 and not QM.can_accept(o2), "the offer being taken leaves the list")
	page([], {}, {"a2": {"pending": true}})
	QM.sync()
	check(game.s["cash"] == 94 and game.s["stock"]["bread"] == bread_before, "still pending: nothing settles")
	page([], {}, {"a2": {"ok": true, "id": ""}})
	QM.sync()
	check(game.s["stock"]["bread"] == bread_before + 2 and game.s["cash"] == 94, "confirmed: 2 breads arrive, coins stay paid")
	check(abs(game.avg_cost("bread") - (15.0 + 6.0) / 7.0) < 0.01, "the goods come in at what they cost")
	QM.sync()
	check(game.s["stock"]["bread"] == bread_before + 2, "settling twice changes nothing")

	# ---- a refused accept gives everything back ----
	page([offer("10", 0, bread, 1, 5)])
	QM.accept(QM.offers(0)[0])
	var held_cash: int = game.s["cash"]
	page([], {}, {"a10": {"ok": false, "error": "HostError: Error(Contract, #8)"}})
	QM.sync()
	check(game.s["cash"] == held_cash + 5, "refused: the coins come back")

	# ---- accepting an offer to buy: goods held, coins arrive ----
	page([offer("11", 1, bread, 3, 6)])
	var cash0: int = game.s["cash"]
	var stock0: int = game.s["stock"]["bread"]
	check(QM.accept(QM.offers(1)[0]), "accepting a buyer works")
	check(game.s["stock"]["bread"] == stock0 - 3 and game.s["cash"] == cash0, "3 breads held, no coins yet")
	page([], {}, {"a11": {"ok": true, "id": ""}})
	QM.sync()
	check(game.s["cash"] == cash0 + 18, "confirmed: 18 coins arrive")
	check(int(game.s["day_sales"].get("bread", {}).get("coins", 0)) >= 18, "the sale shows in the day's list")
	page([offer("12", 1, rope, 1, 9)])
	check(not QM.can_accept(QM.offers(1)[0]), "a buyer of something the player has none of cannot be served")

	# ---- the answer lost with a page reload: the chain's record decides ----
	page([offer("13", 0, bread, 1, 4)])
	QM.accept(QM.offers(0)[0])
	var s13: int = game.s["stock"]["bread"]
	page([], {"13": offer("13", 0, bread, 1, 4, 1, ME)})
	QM.sync()
	check(game.s["stock"]["bread"] == s13 + 1, "no answer but the chain shows it filled by me: settled")
	page([offer("14", 0, bread, 1, 4)])
	QM.accept(QM.offers(0)[0])
	var c14: int = game.s["cash"]
	page([], {"14": offer("14", 0, bread, 1, 4, 1, OTHER)})
	QM.sync()
	check(game.s["cash"] == c14 + 4, "no answer and the chain shows it filled by someone else: given back")

	# ---- posting ----
	check(QM.why_not_post(0, "bread", 99, 3) == "qty", "too many units")
	check(QM.why_not_post(0, "bread", 1, 0) == "price" and QM.why_not_post(0, "bread", 1, 501) == "price", "price out of range")
	check(QM.why_not_post(0, "rope", 1, 3) == "stock", "selling what you do not have")
	check(QM.why_not_post(1, "rope", 10, 500) == "coins", "wanting more than you can pay")
	check(QM.why_not_post(0, "nothing", 1, 3) == "good", "a good outside the catalogue")
	page([])
	var cash1: int = game.s["cash"]
	var stock1: int = game.s["stock"]["bread"]
	check(QM.post(0, "bread", 2, 5), "posting an offer to sell works")
	check(game.s["stock"]["bread"] == stock1 - 2 and QM.open_count() == 1, "the 2 breads are held, and the offer waits for its number")
	check(QM.own()[0]["state"] == "waiting", "the offer is listed as waiting")
	page([], {}, {"p1": {"ok": true, "id": "21"}})
	QM.sync()
	check(QM.own()[0]["id"] == "21" and QM.own()[0]["state"] == "open", "numbered by the chain: now an open offer")
	# someone takes it
	page([], {"21": offer("21", 0, bread, 2, 5, 1, OTHER, ME)})
	QM.sync()
	check(game.s["cash"] == cash1 + 10 and QM.open_count() == 0, "filled: the 10 coins arrive, once")
	QM.sync()
	check(game.s["cash"] == cash1 + 10, "settling twice changes nothing")

	# posting an offer to buy; withdrawing it returns the coins
	var cash2: int = game.s["cash"]
	check(QM.post(1, "rope", 2, 7), "posting an offer to buy works")
	check(game.s["cash"] == cash2 - 14, "the 14 coins are held")
	page([], {}, {"p2": {"ok": true, "id": "22"}})
	QM.sync()
	QM.cancel("22")
	check(QM.own()[0]["state"] == "withdrawing", "withdrawing is marked while the chain decides")
	check(game.s["cash"] == cash2 - 14, "nothing is given back until the chain says cancelled")
	page([], {"22": offer("22", 1, rope, 2, 7, 2, "", ME)})
	QM.sync()
	check(game.s["cash"] == cash2 and QM.open_count() == 0, "cancelled on the chain: the coins are back")

	# an expired own offer is closed so its goods come back
	QM.post(0, "bread", 1, 9)
	page([], {}, {"p3": {"ok": true, "id": "23"}})
	QM.sync()
	var stock3: int = game.s["stock"]["bread"]
	page([], {"23": offer("23", 0, bread, 1, 9, 0, "", ME, 100)}, {}, 150)
	QM.sync()
	check(QM.own()[0]["state"] == "withdrawing", "an expired offer is withdrawn by the game")
	page([], {"23": offer("23", 0, bread, 1, 9, 2, "", ME, 100)}, {}, 151)
	QM.sync()
	check(game.s["stock"]["bread"] == stock3 + 1, "the goods of an expired offer come back")

	# a refused post gives back what it held
	var cash4: int = game.s["cash"]
	QM.post(1, "rope", 1, 4)
	check(game.s["cash"] == cash4 - 4, "held for a post")
	page([], {}, {"p4": {"ok": false, "error": "limit"}})
	QM.sync()
	check(game.s["cash"] == cash4 and QM.open_count() == 0, "refused post: the coins come back")

	# a post with no answer: adopted from the book, or given back after a while
	QM.post(0, "bread", 1, 8)
	var stock5: int = game.s["stock"]["bread"]
	page([offer("31", 0, bread, 1, 8, 0, "", ME)])
	QM.sync()
	check(QM.own()[0]["id"] == "31", "a post whose answer was lost is found in the book")
	QM.cancel("31")
	page([], {"31": offer("31", 0, bread, 1, 8, 2, "", ME)})
	QM.sync()
	var cash6: int = game.s["cash"]
	QM.post(1, "rope", 1, 4)
	page([], {}, {}, 100)
	QM.sync()
	check(QM.open_count() == 1, "an unanswered post is kept for a while")
	page([], {}, {}, 300)
	QM.sync()
	check(QM.open_count() == 0 and game.s["cash"] == cash6, "and given back when the chain never heard of it")

	# the limit of three open offers
	for i in 3:
		QM.post(1, "rope", 1, 1)
	check(QM.open_count() == 3 and QM.why_not_post(1, "rope", 1, 1) == "limit", "three open offers at most")

	# the state survives a save and a load
	game.save_game()
	var held_before: int = QM.open_count()
	game.load_game()
	check(QM.open_count() == held_before and int(game.s["cash"]) == total_cash(), "open offers survive a save and a load")
	print("quay market: checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)
