extends Node
## A single owner for all multi-folder tweens. Cancelling also clears cards in transit.

var archive
var arrangement: Tween
var in_transit = []


func fly_pile(t: float, node: Node3D, src: Transform3D, dst: Transform3D):
	var lift = src.origin + Vector3(0, 1.35, 0)
	var glide = dst.origin.lerp(src.origin, .22)
	glide.y = 2.05
	glide.z = maxf(glide.z, .38)
	var pose = src.interpolate_with(dst, 1. - pow(1. - t, 2.))
	pose.origin = src.origin.bezier_interpolate(lift, glide, dst.origin, t)
	node.global_transform = pose


func finish_returns():
	archive.filing = false
	for card in in_transit:
		card.hide()
		card.queue_free()
	in_transit.clear()


func move_files(piles, previous, returning):
	cancel()
	if piles.is_empty() and returning.is_empty():
		return
	in_transit = returning
	archive.filing = not returning.is_empty()
	var wait_for_drawer = archive.OPEN_TIME - archive.elapsed
	begin()
	var slot = Transform3D(Basis(Vector3.RIGHT, 1.43).scaled(Vector3.ONE * .95), archive.open_slot())
	for i in returning.size():
		var card = returning[i]
		var delay = wait_for_drawer + .24 * i / returning.size()
		arrangement.tween_method(fly_pile.bind(card, slot, card.global_transform), 1., 0., .92).set_delay(
			delay
		)
		arrangement.tween_callback(card.hide).set_delay(delay + .92)
	for i in piles.size():
		var pile = piles[i]
		var delay = wait_for_drawer + .36 * i / piles.size()
		var moving = false
		for card in pile.cards:
			var url = card.get_meta("url")
			var dst = card.global_transform
			if previous.has(url):
				var src = previous[url]
				if not dst.is_equal_approx(src):
					moving = true
					card.global_transform = src
					arrangement.tween_property(card, "global_transform", dst, .56).set_delay(
						.23 if returning.size() else .0
					)
			else:
				moving = true
				card.hide()
				archive.filing = true
				card.global_transform = slot
				arrangement.tween_callback(card.show).set_delay(delay)
				arrangement.tween_method(fly_pile.bind(card, slot, dst), 0., 1., .98).set_delay(delay)
		if moving:
			pile.count.hide()
			arrangement.tween_callback(pile.count.show).set_delay(delay + .98)
	arrangement.chain().tween_callback(finish_returns)


func sort(piles, old):
	if piles.is_empty():
		return
	begin()
	for i in piles.size():
		var p = piles[i]
		for j in p.cards.size():
			var obj = p.cards[j]
			var dst = obj.global_transform
			var src = old.get(obj.get_meta("url"), Transform3D(dst.basis, Vector3(4.9, .45, 0)))
			obj.global_transform = src
			var mid = src.interpolate_with(dst, .5)
			mid.origin.y += .32 + i * .036
			var delay = i * .025 + j * .016
			arrangement.tween_property(obj, "global_transform", mid, .24).set_delay(delay)
			arrangement.tween_property(obj, "global_transform", dst, .29).from(mid).set_delay(delay + .24)


func settle():
	if arrangement and arrangement.is_running():
		arrangement.custom_step(3.0)


func cancel():
	if arrangement:
		arrangement.kill()
	finish_returns()


func filing():
	return not in_transit.is_empty()


func when_filed(callback):
	if filing():
		arrangement.finished.connect(callback, CONNECT_ONE_SHOT)
	else:
		callback.call()


func begin():
	arrangement = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
