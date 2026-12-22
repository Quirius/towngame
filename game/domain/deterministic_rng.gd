class_name DeterministicRng
extends RefCounted
## Simulation-owned deterministic gameplay RNG (P1).
##
## Algorithm: PCG32 XSH-RR (64-bit LCG state, 64-bit odd increment, 32-bit
## output), seeded exactly like the reference pcg32_srandom(initstate, initseq),
## so the published reference vectors apply. Bounded integers use rejection
## sampling over 32-bit outputs (no modulo bias); this bounding rule is
## TownGame-specific and versioned with the generator.
##
## All 64-bit unsigned values are held as two non-negative 32-bit halves, so
## every intermediate stays inside positive int64 range; nothing relies on
## signed overflow behaviour. Serialized 64-bit values are decimal strings.
##
## Not for cosmetic randomness: cosmetic effects must use a separate source so
## they never consume or reveal gameplay draws.

const ALGORITHM := "pcg32-xsh-rr"
const VERSION := 1

const _KEYS := ["algorithm", "version", "state", "increment", "draws"]
const _M16 := 0xFFFF
const _M32 := 0xFFFFFFFF
const _TWO_POW_32 := 0x100000000
## 6364136223846793005, the PCG32 default multiplier.
const _MULT_HI := 0x5851F42D
const _MULT_LO := 0x4C957F2D
## Largest number of 32-bit outputs a generator may ever consume. Reaching it is
## an explicit exhaustion condition (see has_overrun), never a counter wrap.
const MAX_DRAWS := 1 << 62

var _state_hi: int = 0
var _state_lo: int = 0
var _inc_hi: int = 0
var _inc_lo: int = 1
## Number of 32-bit outputs consumed since seeding (rejections included).
var _draws: int = 0
## Set when a draw was requested after MAX_DRAWS; the generator then returns 0
## without advancing. Not serialized: an overrun generator is invalid state.
var _overrun: bool = false


## Creates a generator equivalent to pcg32_srandom(seed_value, stream_id).
## Both arguments must be non-negative. Returns null on invalid input.
static func from_seed(seed_value: int, stream_id: int) -> DeterministicRng:
	if seed_value < 0 or stream_id < 0:
		push_error("DeterministicRng.from_seed: seed and stream must be non-negative")
		return null
	var rng := DeterministicRng.new()
	var stream_hi := stream_id >> 32
	var stream_lo := stream_id & _M32
	rng._state_hi = 0
	rng._state_lo = 0
	rng._inc_hi = ((stream_hi << 1) | (stream_lo >> 31)) & _M32
	rng._inc_lo = ((stream_lo << 1) | 1) & _M32
	rng._step()
	var seeded := _add64(rng._state_hi, rng._state_lo, seed_value >> 32, seed_value & _M32)
	rng._state_hi = seeded[0]
	rng._state_lo = seeded[1]
	rng._step()
	rng._draws = 0
	return rng


## True when next_int_range(min_value, max_value) is well defined: min <= max
## and at most 2^32 possible values. Any int64 endpoints are accepted; the span
## is checked without a subtraction that could overflow.
static func is_valid_range(min_value: int, max_value: int) -> bool:
	if min_value > max_value:
		return false
	if min_value < 0 and max_value >= 0:
		# max - min may exceed int64; min + (2^32 - 1) cannot overflow for min < 0.
		return max_value <= min_value + (_TWO_POW_32 - 1)
	# Same sign: the difference always fits in int64.
	return max_value - min_value <= _TWO_POW_32 - 1


## Next raw 32-bit output in [0, 2^32 - 1]. After MAX_DRAWS outputs the
## generator stops advancing, returns 0 and reports has_overrun(); callers that
## draw (the resolver) must check it and discard the result.
func next_u32() -> int:
	if _draws >= MAX_DRAWS:
		_overrun = true
		return 0
	_draws += 1
	return _step()


## Uniform integer in [min_value, max_value] inclusive. Always consumes at least
## one output (also for a single-value range); outputs at or above the largest
## multiple of the span are rejected and redrawn. Callers validate bounds with
## is_valid_range first; invalid bounds report an error and consume nothing.
func next_int_range(min_value: int, max_value: int) -> int:
	if not is_valid_range(min_value, max_value):
		push_error("DeterministicRng.next_int_range: invalid range [%d, %d]" % [min_value, max_value])
		return min_value
	var span := max_value - min_value + 1
	var limit := _TWO_POW_32 - (_TWO_POW_32 % span)
	var r := next_u32()
	while r >= limit:
		r = next_u32()
	return min_value + r % span


func get_draw_count() -> int:
	return _draws


func remaining_draws() -> int:
	return MAX_DRAWS - _draws


func has_overrun() -> bool:
	return _overrun


func duplicate_rng() -> DeterministicRng:
	var copy := DeterministicRng.new()
	copy._state_hi = _state_hi
	copy._state_lo = _state_lo
	copy._inc_hi = _inc_hi
	copy._inc_lo = _inc_lo
	copy._draws = _draws
	copy._overrun = _overrun
	return copy


func equals(other: DeterministicRng) -> bool:
	return other != null and _overrun == other._overrun and to_dict() == other.to_dict()


func to_dict() -> Dictionary:
	return {
		"algorithm": ALGORITHM,
		"version": str(VERSION),
		"state": u64_to_decimal(_state_hi, _state_lo),
		"increment": u64_to_decimal(_inc_hi, _inc_lo),
		"draws": str(_draws),
	}


## Strict inverse of to_dict(). Returns null and appends to errors on any
## missing/unknown key, non-string value, malformed decimal, even increment or
## unsupported algorithm/version.
static func from_dict(data: Variant, errors: Array[String]) -> DeterministicRng:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("rng: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != _KEYS.size():
		errors.append("rng: expected exactly keys %s" % [_KEYS])
		return null
	for key in _KEYS:
		if not d.has(key):
			errors.append("rng: missing key '%s'" % key)
			return null
		if typeof(d[key]) != TYPE_STRING:
			errors.append("rng: '%s' must be a string" % key)
			return null
	if d["algorithm"] != ALGORITHM:
		errors.append("rng: unsupported algorithm '%s' (expected '%s')" % [d["algorithm"], ALGORITHM])
		return null
	if d["version"] != str(VERSION):
		errors.append("rng: unsupported version '%s' (expected '%d')" % [d["version"], VERSION])
		return null
	var state := decimal_to_u64(d["state"])
	if state.is_empty():
		errors.append("rng: 'state' is not a valid unsigned 64-bit decimal")
		return null
	var inc := decimal_to_u64(d["increment"])
	if inc.is_empty():
		errors.append("rng: 'increment' is not a valid unsigned 64-bit decimal")
		return null
	if (inc[1] & 1) == 0:
		errors.append("rng: 'increment' must be odd")
		return null
	var draws := decimal_to_u64(d["draws"])
	if draws.is_empty() or draws[0] > 0x7FFFFFFF:
		errors.append("rng: 'draws' is not a valid non-negative 64-bit decimal")
		return null
	if ((draws[0] << 32) | draws[1]) > MAX_DRAWS:
		errors.append("rng: 'draws' exceeds MAX_DRAWS")
		return null
	var rng := DeterministicRng.new()
	rng._state_hi = state[0]
	rng._state_lo = state[1]
	rng._inc_hi = inc[0]
	rng._inc_lo = inc[1]
	rng._draws = (draws[0] << 32) | draws[1]
	return rng


## Canonical decimal text of the unsigned 64-bit value hi * 2^32 + lo.
@warning_ignore("integer_division")
static func u64_to_decimal(hi: int, lo: int) -> String:
	var limbs := PackedInt64Array([hi >> 16, hi & _M16, lo >> 16, lo & _M16])
	var digits := ""
	while limbs[0] != 0 or limbs[1] != 0 or limbs[2] != 0 or limbs[3] != 0:
		var rem := 0
		for k in 4:
			var cur := rem * 0x10000 + limbs[k]
			limbs[k] = cur / 10
			rem = cur % 10
		digits = str(rem) + digits
	return digits if not digits.is_empty() else "0"


## Parses canonical unsigned decimal text (no sign, no leading zeros, at most
## 2^64 - 1). Returns [hi, lo] or an empty array when invalid.
static func decimal_to_u64(text: String) -> PackedInt64Array:
	var invalid := PackedInt64Array()
	if text.is_empty() or text.length() > 20:
		return invalid
	if text.length() > 1 and text.unicode_at(0) == 48:
		return invalid
	var limbs := PackedInt64Array([0, 0, 0, 0])
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 48 or c > 57:
			return invalid
		var carry := c - 48
		for k in 4:
			var v := limbs[k] * 10 + carry
			limbs[k] = v & _M16
			carry = v >> 16
		if carry != 0:
			return invalid
	return PackedInt64Array([(limbs[3] << 16) | limbs[2], (limbs[1] << 16) | limbs[0]])


## One PCG32 step: advances the LCG and returns the XSH-RR output of the old state.
func _step() -> int:
	var old_hi := _state_hi
	var old_lo := _state_lo
	var product := _mul64(old_hi, old_lo, _MULT_HI, _MULT_LO)
	var next := _add64(product[0], product[1], _inc_hi, _inc_lo)
	_state_hi = next[0]
	_state_lo = next[1]
	# xorshifted = uint32(((old >> 18) ^ old) >> 27)
	var shifted_lo := ((old_lo >> 18) | (old_hi << 14)) & _M32
	var shifted_hi := old_hi >> 18
	var x_hi := old_hi ^ shifted_hi
	var x_lo := old_lo ^ shifted_lo
	var xorshifted := ((x_lo >> 27) | (x_hi << 5)) & _M32
	# rot = old >> 59; rotate right by rot.
	var rot := old_hi >> 27
	return ((xorshifted >> rot) | (xorshifted << ((32 - rot) & 31))) & _M32


## (a * b) mod 2^64 using 16-bit limbs; returns [hi, lo].
static func _mul64(a_hi: int, a_lo: int, b_hi: int, b_lo: int) -> PackedInt64Array:
	var a := PackedInt64Array([a_lo & _M16, a_lo >> 16, a_hi & _M16, a_hi >> 16])
	var b := PackedInt64Array([b_lo & _M16, b_lo >> 16, b_hi & _M16, b_hi >> 16])
	var r := PackedInt64Array([0, 0, 0, 0])
	for i in 4:
		for j in 4 - i:
			r[i + j] += a[i] * b[j]
	var carry := 0
	for k in 4:
		var v := r[k] + carry
		r[k] = v & _M16
		carry = v >> 16
	return PackedInt64Array([(r[3] << 16) | r[2], (r[1] << 16) | r[0]])


## (a + b) mod 2^64; returns [hi, lo].
static func _add64(a_hi: int, a_lo: int, b_hi: int, b_lo: int) -> PackedInt64Array:
	var lo := a_lo + b_lo
	var hi := (a_hi + b_hi + (lo >> 32)) & _M32
	return PackedInt64Array([hi, lo & _M32])
