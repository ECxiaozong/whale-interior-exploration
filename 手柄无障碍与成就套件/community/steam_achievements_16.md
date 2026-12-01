# Whale Requiem · Steam 成就

Steamworks API Name 与本地键共用。图标见 [4 × 4 图集](achievement_icons.png)，坐标为左上原点的像素矩形。所有辅助设置均可获取成就。

| API Name | English | 简体中文 | Hidden | 判定 | 图标矩形 |
|---|---|---|---|---|---|
| WR_ACT_01 | **Between the Teeth** · Complete Act 1 (Mouth). | **齿间行** · 完成第1幕「口腔」。 | 否 | `act_end:R04` | 0, 0, 64, 64 |
| WR_ACT_02 | **The Lock Opens** · Complete Act 2 (Stomach). | **胃闸开** · 完成第2幕「胃囊」。 | 否 | `act_end:R10` | 64, 0, 64, 64 |
| WR_ACT_03 | **Breath Held** · Complete Act 3 (Lung). | **留一口气** · 完成第3幕「肺气道」。 | 否 | `act_end:R16` | 128, 0, 64, 64 |
| WR_ACT_04 | **Between Beats** · Complete Act 4 (Heart). | **心跳之间** · 完成第4幕「心室」。 | 否 | `act_end:R21` | 192, 0, 64, 64 |
| WR_ACT_05 | **Dream Severed** · Complete Act 5 (Brain). | **梦断** · 完成第5幕「大脑」。 | 是 | `act_end:R26` | 0, 64, 64, 64 |
| WR_ACT_06 | **Back to Sea** · Complete Act 6 (Requiem). | **重返海面** · 完成第6幕「归途」。 | 是 | `act_end:R30` | 64, 64, 64, 64 |
| WR_RECOIL | **Kickback** · Recoil off a hard wall. | **后坐力** · 用虾枪在硬壁上反冲。 | 否 | `shrimp_shoot_hard` | 128, 64, 64, 64 |
| WR_MUFFLED | **Swallowed Sound** · Fire into an absorbing wall. | **闷响** · 命中吸能软壁。 | 否 | `shrimp_shoot_soft_muffled` | 192, 64, 64, 64 |
| WR_CLING | **Suction Cup** · Attach to a wall with the octopus crown. | **吸盘** · 用章鱼头冠吸住墙面。 | 否 | `octo_cling` | 0, 128, 64, 64 |
| WR_SLIP | **Lost Grip** · Slip on a mucus wall. | **滑手** · 在黏液墙上打滑。 | 否 | `octo_slip_mucus` | 64, 128, 64, 64 |
| WR_INFLATE | **A Little Rounder** · Inflate the pufferfish. | **鼓成一团** · 成功鼓起河豚。 | 否 | `puffer_inflate` | 128, 128, 64, 64 |
| WR_ORANGE | **Citrus Peel** · Eat an orange. | **一瓣橘子** · 吃下一颗橘子。 | 否 | `orange_eaten` | 192, 128, 64, 64 |
| WR_ANCHOR | **Weigh Anchor** · Pull the final rusted anchor free. | **起锚** · 拔出终门的锈锚。 | 是 | `anchor_pulled` | 0, 192, 64, 64 |
| WR_COMPASS | **Eight Bearings** · Fire in all eight directions in one play session. | **八面回声** · 在一次游戏会话内朝八个方向各开一枪。 | 否 | `unique_shot_sectors=8` | 64, 192, 64, 64 |
| WR_UNBROKEN | **An Unbroken Thread** · Reach the sea without dying in this run. | **命线未断** · 本轮零死亡完成全程。 | 是 | `finish:deaths=0` | 128, 192, 64, 64 |
| WR_UNDERTOW | **Beat the Undertow** · Finish all thirty rooms in under 30 minutes of IGT. | **抢在退潮前** · 以低于30分钟的游戏内计时走完30房。 | 否 | `finish:igt_ms<1800000` | 192, 192, 64, 64 |
