extends RefCounted

# A hero as the game shows it, for scripts/tools/show_figures.gd: {"hero": {"class", "tier", "stance", "right", "left",
# "helm"}, "table": "ACTION|stance|town", "t", "dir"}; right, left and helm are engine item graphics, -1 for none.

const Hero = preload("res://scripts/remake/character/remake_character.gd")
const Gear = preload("res://scripts/remake/character/remake_gear.gd")
const Items = preload("res://scripts/remake/figures/hero_items.gd")
const Animator = preload("res://scripts/remake/character/remake_animator.gd")


static func make(job: Dictionary) -> Node3D:
	var h: Dictionary = job["hero"]
	var c := Hero.new(int(h.get("class", 0)))
	var g := Gear.new()
	g.tier = int(h.get("tier", 0))
	g.stance = str(h.get("stance", "unarmed"))
	g.right_item = int(h.get("right", -1))
	g.left_item = int(h.get("left", -1))
	g.right = "sword" if g.right_item >= 0 else ""
	g.left = "" if g.left_item < 0 else ("shield_small" if Items.is_shield(g.left_item) else "bow")
	g.helm = int(h.get("helm", -1))
	var parts := (str(job.get("table", "STAND")) + "||").split("|")
	c._town = parts[2] == "town"
	c.set_gear(g)
	c.apply_pose(Animator.sample(c.library(parts[0], g.stance, c._town), float(job.get("t", 0.0))))
	c.set_facing(Animator.dir_to_angle(int(job.get("dir", 0))))
	return c
