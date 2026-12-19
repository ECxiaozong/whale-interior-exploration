extends RefCounted
## 中文名与陈列架共用 SpecialArt。描述只在拾取时出现，不提前揭示解法。
const Art := preload("res://scripts/special_orange_art.gd")
# 果实编号 → 中文小记、英文名、英文小记
const ENTRIES := {
	1: ["大白鲨？我就看见个大下巴。", "Tide Pearl", "A great white? All I saw was jaws."],
	2: ["每掰下一瓣，就多长一根枝。", "Coral Reef", "Pick a slice. Grow a branch."],
	3: ["连胃酸都没能泡掉它的酸味。", "Acid Glow", "Still sour after all that soaking."],
	4: ["六个面，只有一面是甜的。", "Salt Cube", "Six sides. Only one is sweet."],
	5: ["戳一下，连籽都鼓了起来。", "Puffer Bubble", "Even the seeds puff up."],
	6: ["分开两瓣，还能听见同一声心跳。", "Twin Ribs", "Two halves share a heartbeat."],
	7: ["吹灭了灯，它才敢探出头。", "Violet Wisp", "It peeks out when the flame dies."],
	8: ["沉船打捞上来的，分量十足。", "Anchor Mark", "Heavy with a shipwreck's worth of salt."],
	9: ["凑近看，里面的你先眨了眼。", "Mirror Crystal", "Your reflection blinked first."],
	10: ["我眨了眨眼。它赢了。", "Ember Eye", "I blinked. It won."],
	11: ["一圈又一圈，卷着很久以前的海。", "Whalebone Fossil", "An ancient sea, curled up inside."],
	12: ["飞过那排刺，才尝到这一口甜。", "First Light", "Worth the flight over those spikes."],
	13: ["装进口袋，还在一跳一跳。", "Bean Sprout", "Still hopping in my pocket."],
	14: ["每个泡泡都酸得直打嗝。", "Sour Fizz", "Each bubble gives a tiny hiccup."],
	15: ["轻轻一扇，满袖都是橘子香。", "Folding Fan", "One flick scents the whole room."],
	16: ["羽毛底下藏着一颗小鱼干。", "Pelican Plume", "A dried fish under the feather."],
	17: ["风绕了一圈，带回一粒籽。", "Returning Wind", "The wind came back with a seed."],
	18: ["两颗音符，一颗唱，一颗和。", "Tide Song", "One sings. The other harmonizes."],
	19: ["往回拧半圈，果汁就回来了。", "Backflow Valve", "Half a turn brings the juice back."],
	20: ["手一松，它就往海面跑。", "Buoyant Peel", "Let go and it heads for the surface."],
	21: ["翻过来，露珠还挂在原处。", "Reflection", "Turn it over. The dew stays put."],
	22: ["看它一涨一缩，就知道潮汐了。", "Tide Watch", "It swells and shrinks with the tide."],
	23: ["刚好卡在箱盖那道缝里。", "Crate Seal", "A perfect fit under the lid."],
	24: ["走了一大圈，果香还在身后。", "Switchback", "That scent followed me all the way."],
	25: ["最后一粒沙，迟迟不肯落下。", "Hourglass", "The last grain refuses to fall."],
	41: ["船断成了两截，蓝色的心还在。", "Broken Mast", "The ship split. The blue heart held."],
	43: ["吃完这颗，还能游泳吧？", "Coiled Peel", "I'll still be able to swim, right?"],
	44: ["咬了一口，水底也咔嚓一声。", "Echo", "A second crunch came from below."],
	45: ["戴上它，能当多久的国王？", "Coronation", "How long till the crown goes soft?"],
	46: ["钟落下时，它悄悄接住了尾音。", "Fallen Bell", "It caught the bell's last note."],
	47: ["钩住一朵浪花，舍不得放。", "Heart Hook", "It caught a wave and held on."],
	48: ["曲子散了，最后一弦还在颤。", "Aftertone", "One string still hums."],
	49: ["石壁上的颜料还没干透。", "Mural", "The paint is still wet."],
	50: ["火还没熄。在这儿歇一会儿吧。", "Bone Ember", "The fire's still lit. Rest a while."],
	51: ["风停了，叶片还多转了半圈。", "Pinwheel", "Half a turn after the wind died."],
	52: ["红绳还在。你的名字呢？", "Twin Chimes", "I kept the red cord. Your name...?"],
	53: ["总比心跳抢先半拍。", "Offbeat", "Half a beat ahead of my heart."],
	54: ["离心脏越远，跳得越响。", "Far Pulse", "Farther from the heart, louder still."],
	55: ["刚拔掉瓶塞，里面就打了个哈欠。", "Spring in a Bottle", "I uncorked it. Something yawned."],
	56: ["昨晚的梦里，也骑过这颗星。", "Dream Star", "I rode this star in a dream."],
	57: ["蚌壳一开，滚出一颗圆圆的音符。", "Pearl Note", "A round note rolled out of the shell."],
	58: ["滴下来之前，先在叶尖晃了三下。", "Acid Drop", "It trembled thrice on the leaf before falling."],
	59: ["左脸望着来路，右脸已经看见门后。", "Janus Peel", "One face looks back; the other sees ahead."],
	60: ["剥到最后一瓣，它反问我甜是什么。", "Daylight Lamp", "Last slice left, it asked what sweet means."],
}

static func caption(id: int, english: bool) -> Array:
	var entry: Array = ENTRIES.get(id, ["剥开一瓣，尝到了海风。", "Rare Citrus #%d" % id, "A little taste of the sea."])
	return [entry[1],entry[2]] if english else [Art.info(id).name,entry[0]]
