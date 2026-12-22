class_name WayHash
extends RefCounted
## Repeatable random numbers from whole numbers: the same place always gets the same trees,
## fields and buildings, on any thread. From NoisyTerrain's _hash().


## 0 up to (not including) 1.
static func unit(x: int, y: int, salt: int) -> float:
	var h: int = (x * 374761393 + y * 668265263 + salt * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0
