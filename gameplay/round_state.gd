extends RefCounted

enum Phase { LOBBY, WORLD_INITIALIZATION, COUNTDOWN, ACTIVE, ROUND_ENDED, RETURN_TO_LOBBY }
enum Outcome { NONE, TIME_EXPIRED, VICTORY, DEFEAT, PARTIAL_ESCAPE }

const INITIALIZATION_MS := 8000
const COUNTDOWN_MS := 3000
const ACTIVE_MS := 480000

var id := 0
var phase := Phase.LOBBY
var outcome := Outcome.NONE
var deadline_ms := 0

func begin(round_id: int, now_ms: int, timeout_ms: int) -> bool:
	if phase != Phase.LOBBY or round_id <= id or round_id > 0xffffffff:
		return false
	id = round_id
	phase = Phase.WORLD_INITIALIZATION
	deadline_ms = now_ms + timeout_ms
	outcome = Outcome.NONE
	return true

func transition(round_id: int, next: int, now_ms: int, duration_ms: int, result: int) -> bool:
	if round_id != id or duration_ms < 0 or duration_ms > ACTIVE_MS:
		return false
	match phase:
		Phase.WORLD_INITIALIZATION:
			if next not in [Phase.COUNTDOWN, Phase.RETURN_TO_LOBBY]:
				return false
		Phase.COUNTDOWN:
			if next not in [Phase.ACTIVE, Phase.RETURN_TO_LOBBY]:
				return false
		Phase.ACTIVE:
			if next != Phase.ROUND_ENDED or result <= Outcome.NONE or result > Outcome.PARTIAL_ESCAPE:
				return false
		Phase.ROUND_ENDED:
			if next != Phase.RETURN_TO_LOBBY:
				return false
		Phase.RETURN_TO_LOBBY:
			if next != Phase.LOBBY:
				return false
		_:
			return false
	if next in [Phase.COUNTDOWN, Phase.ACTIVE]:
		if duration_ms == 0:
			return false
	elif duration_ms != 0:
		return false
	if next != Phase.ROUND_ENDED and result != Outcome.NONE:
		return false
	phase = next as Phase
	deadline_ms = now_ms + duration_ms if duration_ms > 0 else 0
	if phase == Phase.ROUND_ENDED:
		outcome = result as Outcome
	elif phase == Phase.LOBBY:
		outcome = Outcome.NONE
	return true

func remaining_ms(now_ms: int) -> int:
	return maxi(0, deadline_ms - now_ms)
