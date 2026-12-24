class_name P4Wire
extends RefCounted
## Strict schema-driven conversion for P4 values: the P2Wire contract plus
## ordered lists.
##
## Schemas are the P2Wire schemas (leaf names and exact-key Dictionaries) and
## additionally a list schema written as an Array [element_schema, max_size]:
## an Array of at most max_size elements, each matching element_schema, order
## preserved (meaning of the order, e.g. ascending ids, is checked by P4Rules).
## Leaves are delegated to P2Wire unchanged, so every integer is still a
## canonical decimal string and no JSON number or float is accepted anywhere.
## Arrays and dictionaries are produced untyped.

const P2WireScript := preload("res://domain/p2_wire.gd")


## In-memory value -> wire value, or null after appending to errors.
static func to_wire(value: Variant, schema: Variant, path: String, errors: Array[String]) -> Variant:
	if typeof(schema) == TYPE_ARRAY:
		if not _is_list_schema(schema):
			errors.append("%s: unknown schema" % path)
			return null
		if typeof(value) != TYPE_ARRAY or (value as Array).size() > schema[1]:
			errors.append("%s: expected a list of at most %d entries" % [path, schema[1]])
			return null
		var out := []
		var items: Array = value
		for i in items.size():
			var item: Variant = to_wire(items[i], schema[0], "%s[%d]" % [path, i], errors)
			if typeof(item) == TYPE_NIL:
				return null
			out.append(item)
		return out
	if typeof(schema) == TYPE_DICTIONARY:
		if typeof(value) != TYPE_DICTIONARY or not P2WireScript.has_exact_keys(value, schema):
			errors.append("%s: expected exactly keys %s" % [path, P2WireScript.sorted_keys(schema)])
			return null
		var out := {}
		for key in P2WireScript.sorted_keys(schema):
			var item: Variant = to_wire(value[key], schema[key], path + "." + key, errors)
			if typeof(item) == TYPE_NIL:
				return null
			out[key] = item
		return out
	return P2WireScript.to_wire(value, schema, path, errors)


## Wire value -> in-memory value, or null after appending to errors.
static func from_wire(data: Variant, schema: Variant, path: String, errors: Array[String]) -> Variant:
	if typeof(schema) == TYPE_ARRAY:
		if not _is_list_schema(schema):
			errors.append("%s: unknown schema" % path)
			return null
		if typeof(data) != TYPE_ARRAY or (data as Array).size() > schema[1]:
			errors.append("%s: expected a list of at most %d entries" % [path, schema[1]])
			return null
		var out := []
		var items: Array = data
		for i in items.size():
			var item: Variant = from_wire(items[i], schema[0], "%s[%d]" % [path, i], errors)
			if typeof(item) == TYPE_NIL:
				return null
			out.append(item)
		return out
	if typeof(schema) == TYPE_DICTIONARY:
		if typeof(data) != TYPE_DICTIONARY or not P2WireScript.has_exact_keys(data, schema):
			errors.append("%s: expected exactly keys %s" % [path, P2WireScript.sorted_keys(schema)])
			return null
		var out := {}
		for key in P2WireScript.sorted_keys(schema):
			var item: Variant = from_wire(data[key], schema[key], path + "." + key, errors)
			if typeof(item) == TYPE_NIL:
				return null
			out[key] = item
		return out
	return P2WireScript.from_wire(data, schema, path, errors)


## Canonical JSON text of value under schema; "" when it does not match.
static func canonical_text(value: Variant, schema: Variant) -> String:
	var errors: Array[String] = []
	var wire: Variant = to_wire(value, schema, "value", errors)
	return "" if typeof(wire) == TYPE_NIL else JSON.stringify(wire, "", true)


static func _is_list_schema(schema: Array) -> bool:
	return schema.size() == 2 and typeof(schema[1]) == TYPE_INT and schema[1] >= 0
