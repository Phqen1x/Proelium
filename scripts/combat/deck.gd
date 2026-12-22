extends RefCounted
## Draw pile, hand and discard pile for one fight. Shuffles with the fight's
## seeded RNG so a seed replays the same draws.

const MAX_HAND := 10

var draw_pile: Array = []
var hand: Array = []
var discard: Array = []
var _rng: RandomNumberGenerator


func setup(card_ids: Array, rng: RandomNumberGenerator) -> void:
	_rng = rng
	draw_pile = card_ids.duplicate()
	hand.clear()
	discard.clear()
	shuffle(draw_pile)


## Fisher-Yates with our own RNG (Array.shuffle() uses the global one).
func shuffle(cards: Array) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = cards[i]
		cards[i] = cards[j]
		cards[j] = tmp


## Draws up to `count` cards, reshuffling the discard pile when the draw pile
## runs out. Returns how many were drawn.
func draw(count: int) -> int:
	var drawn := 0
	for i in count:
		if hand.size() >= MAX_HAND:
			break
		if draw_pile.is_empty():
			if discard.is_empty():
				break
			draw_pile = discard
			discard = []
			shuffle(draw_pile)
		hand.append(draw_pile.pop_back())
		drawn += 1
	return drawn


## Moves the card at `hand_pos` to the discard pile and returns its id.
func play(hand_pos: int) -> String:
	var card_id: String = hand[hand_pos]
	hand.remove_at(hand_pos)
	discard.append(card_id)
	return card_id


func discard_hand() -> void:
	discard.append_array(hand)
	hand.clear()


func total_cards() -> int:
	return draw_pile.size() + hand.size() + discard.size()
