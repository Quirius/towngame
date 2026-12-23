class_name P2Wire
extends RefCounted
## Strict schema-driven conversion between P2 in-memory values and their
## canonical serialized form (shared by P2MonthState and P2GenerationEnvelope).
##
## A schema is a leaf name or a Dictionary of key -> schema (exact key set:
## missing and unknown keys are rejected). Leaves:
##   "int"     int in memory, canonical signed 64-bit decimal string on the wire
##   "nat"     same, but >= 0
##   "id"      stable id string (MonthState.is_valid_stable_id)
##   "bool"    bool in memory and JSON bool on the wire (never 0/1 or "true")
##   "id_set"  Array of stable ids in strictly increasing order
##   "id_seq"  Array of distinct stable ids in a meaningful order
## No JSON numbers or floats are accepted anywhere. Arrays and dictionaries are
## produced untyped so decoded values compare equal to freshly built ones.
## Range limits beyond int64 / sign are semantic and checked by P2Rules.

const MonthStateScript := preload("res://domain/month_state.gd")


## In-memory value -> wire value, or null after appending to errors.
static func to_wire(value: Variant, schema: Variant, path: String, errors: Array[String]) -> Variant:
	if typeof(schema) == TYPE_DICTIONARY:
		if typeof(value) != TYPE_DICTIONARY or not has_exact_keys(value, schema):
			errors.append("%s: expected exactly keys %s" % [path, sorted_keys(schema)])
			return null
		var out := {}
		for key in sorted_keys(schema):
			var item: Variant = to_wire(value[key], schema[key], path + "." + key, errors)
			if typeof(item) == TYPE_NIL:
				return null
			out[key] = item
		return out
	match schema:
		"int", "nat":
			if typeof(value) != TYPE_INT or (schema == "nat" and value < 0):
				errors.append("%s: expected a %s integer" % [path, "non-negative" if schema == "nat" else "64-bit"])
				return null
			return str(value)
		"id":
			if typeof(value) != TYPE_STRING or not MonthStateScript.is_valid_stable_id(value):
				errors.append("%s: expected a stable id" % path)
				return null
			return value
		"bool":
			if typeof(value) != TYPE_BOOL:
				errors.append("%s: expected a bool" % path)
				return null
			return value
		"id_set", "id_seq":
			return _id_array(value, schema == "id_set", path, errors)
	errors.append("%s: unknown schema" % path)
	return null


## Wire value -> in-memory value, or null after appending to errors.
static func from_wire(data: Variant, schema: Variant, path: String, errors: Array[String]) -> Variant:
	if typeof(schema) == TYPE_DICTIONARY:
		if typeof(data) != TYPE_DICTIONARY or not has_exact_keys(data, schema):
			errors.append("%s: expected exactly keys %s" % [path, sorted_keys(schema)])
			return null
		var out := {}
		for key in sorted_keys(schema):
			var item: Variant = from_wire(data[key], schema[key], path + "." + key, errors)
			if typeof(item) == TYPE_NIL:
				return null
			out[key] = item
		return out
	match schema:
		"int", "nat":
			var parsed := MonthStateScript.parse_int64(data)
			if parsed.is_empty() or (schema == "nat" and parsed[0] < 0):
				errors.append("%s: expected a canonical %s decimal string" % [path, "non-negative" if schema == "nat" else "64-bit"])
				return null
			return parsed[0]
		"id":
			if typeof(data) != TYPE_STRING or not MonthStateScript.is_valid_stable_id(data):
				errors.append("%s: expected a stable id" % path)
				return null
			return data
		"bool":
			if typeof(data) != TYPE_BOOL:
				errors.append("%s: expected a JSON bool" % path)
				return null
			return data
		"id_set", "id_seq":
			return _id_array(data, schema == "id_set", path, errors)
	errors.append("%s: unknown schema" % path)
	return null


static func has_exact_keys(d: Dictionary, schema: Dictionary) -> bool:
	if d.size() != schema.size():
		return false
	for key in schema:
		if not d.has(key):
			return false
	return true


static func sorted_keys(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort()
	return keys


## Untyped copy of an id array; sorted requires strictly increasing order,
## otherwise ids must merely be distinct.
static func _id_array(value: Variant, sorted: bool, path: String, errors: Array[String]) -> Variant:
	if typeof(value) != TYPE_ARRAY:
		errors.append("%s: expected an array of stable ids" % path)
		return null
	var out := []
	for item in value:
		if typeof(item) != TYPE_STRING or not MonthStateScript.is_valid_stable_id(item):
			errors.append("%s: expected an array of stable ids" % path)
			return null
		if out.has(item) or (sorted and not out.is_empty() and item <= out.back()):
			errors.append("%s: ids must be %s" % [path, "strictly increasing" if sorted else "distinct"])
			return null
		out.append(item)
	return out
