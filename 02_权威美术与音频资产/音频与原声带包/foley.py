"""近场拟音。用短共振、空气、颗粒与水泡分层，避免用一条滑音代替动作。"""
import zlib
import numpy as np
from scipy import signal

SR = 44100
EXTRA = [
    ("hippo_step_bone_alt","交替落脚 · 骨面",-14),
    ("hippo_step_flesh_alt","交替落脚 · 软肉",-13),
    ("menu_touch","菜单轻触",-15),
    ("switch_latch","开关换相与拨杆落位",-10),
    ("mirror_turn","镜面翻转",-10),
    ("chest_unlock","宝箱锁扣弹开",-9),
    ("relic_found","取得徽章或奇异橘子",-9),
    ("electric_shock","电击受伤",-7),
    ("bill_call","鹈鹕抬头长鸣",-8),
    ("bill_inhale","鹈鹕蓄力吸气",-9),
    ("bill_dive","鹈鹕扑水",-9),
    ("bill_clack","鹈鹕喙合拢",-7),
    ("bill_swallow","鹈鹕吞鱼",-9),
    ("bill_spit","鹈鹕吐出",-7),
    ("jelly_rise","水母从壁画显形",-8),
    ("jelly_charge","水母蓄电预警",-8),
    ("jelly_arc","水母放电",-7),
    ("jelly_weak","水母虚弱",-8),
    ("jelly_fracture","水母撞断尖刺",-6),
    ("boss_release","首领战结束",-8),
]


def render_cue(key):
    rng = np.random.default_rng(zlib.crc32(key.encode()))
    y = np.zeros(4*SR)
    end = 0

    def add(at, x):
        nonlocal end
        pos = round(at*SR)
        n = len(x)
        fade = min(n//3,round(.009*SR))
        x[-fade:] *= np.linspace(1,0,fade)
        y[pos:pos+n] += x
        end = max(end,pos+n)

    def air(at, dur, lo, hi, gain, attack=.002, decay=4):
        t = np.arange(round(dur*SR))/SR
        filt = signal.butter(2,[lo,hi],fs=SR,btype="bandpass",output="sos")
        x = signal.sosfilt(filt, rng.standard_normal(len(t)))
        env = np.minimum(1,t/attack)*np.exp(-decay*np.maximum(t-attack,0)/dur)
        add(at,x/x.std()*gain*env)

    def body(at, dur, f, gain, material="wood", fall=0, attack=.001, decay=6):
        # Damped modes. Pitch relaxation is fastest immediately after contact.
        t = np.arange(round(dur*SR))/SR
        modes = {
            "wood": [(1,1),(2.76,.43),(4.12,.24),(6.35,.13)],
            "bone": [(1,1),(1.57,.58),(2.42,.45),(3.16,.25),(4.49,.13)],
            "iron": [(1,1),(1.47,.56),(2.09,.42),(3.88,.29),(5.35,.17)],
            "skin": [(1,1),(1.92,.41),(3.05,.16)],
            "glass": [(1,1),(2.003,.25),(3.013,.14),(5.19,.06)],
        }[material]
        phase = f*t + fall*f*dur*.16*(1-np.exp(-t/(dur*.16)))
        x = np.zeros_like(t)
        for r,v in modes:
            x += v*np.sin(2*np.pi*r*phase)*np.exp(-t/dur*decay*(.78+.22*r))
        add(at,gain*x*np.minimum(1,t/attack))

    def bubbles(at, span, count, pitch, gain):
        for _ in range(count):
            start = at+span*rng.random()
            f = pitch*rng.uniform(.6,2.3)
            body(start,rng.uniform(.032,.105),f,gain*rng.uniform(.24,1),"skin",-.45)

    def debris(at, span, count, pitch, gain, material="bone"):
        for _ in range(count):
            d = rng.random()**1.6
            f = pitch*rng.uniform(.6,2.1)
            body(at+span*d,rng.uniform(.029,.131),f,gain*(1-.65*d)*rng.uniform(.35,1),material)

    def thud(at, f, gain):
        body(at,.186,f,gain,"skin",.95)
        air(at,.108,90,920,.31*gain)
        air(at,.048,1200,3800,.13*gain)

    def chime(at, notes, gap, dur, gain):
        for j,n in enumerate(notes):
            f = 440*2**((n-69)/12)
            body(at+j*gap,dur,f,gain/(1+.15*j),"glass",0,.008,4)
            body(at+.013+j*gap,dur,f*1.003,.37*gain,"glass",0,.026,3)

    if key.startswith("hippo_step_"):
        hard = "bone" in key
        ratio = .87 if key.endswith("alt") else 1
        body(0,.085,245*ratio if hard else 154*ratio,.72,"wood" if hard else "skin",.36)
        air(0,.08,270,2100 if hard else 900,.19)
        if hard:
            debris(.004,.028,4,880,.23)
            air(.014,.043,1700,5400,.074)
        else:
            bubbles(.012,.034,3,485,.18)
            air(.02,.071,560,1410,.09)
    elif key=="hippo_jump":
        body(0,.083,215,.56,"wood",.42)
        air(.007,.162,340,2040,.155,.023)
        air(.024,.135,1680,4350,.043,.031)
        body(.017,.132,367,.29,"skin",-.59,.009,5)
    elif key=="hippo_land":
        thud(0,112,.9)
        debris(.01,.088,6,470,.135)
        air(.024,.147,250,1500,.125)
    elif key=="hippo_push_box":
        air(0,.198,110,1100,.3,.024)
        debris(0,.149,13,151,.29,"wood")
        air(.02,.16,1100,3400,.067,.05)
    elif key=="hippo_hurt":
        thud(0,112,1)
        air(.011,.218,730,2810,.14,.016)
        body(.01,.17,424,.46,"skin",.51,.012)
        body(.083,.21,235,.39,"skin",.23,.013)
    elif key=="hippo_death":
        thud(0,58,.86)
        air(.025,1.34,70,860,.14,.21)
        chime(.03,[69,65,62,50],.13,1.22,.23)
    elif key=="hippo_eat_orange":
        for t in (0,.138):
            air(t,.101,700,6600,.24)
            debris(t,.052,10,630,.23,"wood")
            bubbles(t,.097,7,642,.25)
        body(.24,.21,174,.51,"skin",.49)
    elif key.startswith("shrimp_shoot"):
        hard = key.endswith("hard")
        soft = key.endswith("muffled")
        wet = key.endswith("water")
        thud(.002,77 if hard else 101,.98)
        air(0,.087,1050,2250 if soft or wet else 7400,.14 if soft else .31)
        air(.009,.26,190,780 if soft else 2100,.17)
        if hard:
            debris(0,.085,8,860,.35)
            body(.014,.275,304,.37,"bone")
        elif wet:
            bubbles(.008,.26,20,422,.29)
        elif soft:
            body(.02,.154,157,.62,"skin",.67)
        else:
            air(.017,.183,1550,4720,.13)
            body(.006,.125,472,.28,"wood",.56)
    elif key in ("shrimp_break_rock","jelly_fracture"):
        thud(0,68,1.2)
        air(0,.41,120,3300,.31)
        debris(.001,.42,38,445,.34)
        debris(.096,.43,17,1170,.21,"iron")
        if key=="jelly_fracture":
            body(.013,.73,244,.66,"iron")
            chime(.12,[73,80],.07,.95,.32)
    elif key=="shrimp_ignite_candle":
        air(.001,.156,1800,8000,.19)
        air(.018,.36,180,1060,.31,.026)
        debris(.019,.19,9,1630,.12)
        body(.038,.53,884,.21,"glass")
    elif key in ("puffer_inflate","puffer_deflate","puffer_spike_poke"):
        puff = key.endswith("inflate")
        if key.endswith("poke"):
            debris(0,.014,4,1100,.34)
            body(.003,.146,368,.52,"skin",.82)
        air(0,.394,260,1900,.27,.145 if puff else .008)
        air(.026,.33,1680,6010,.083,.082)
        bubbles(.018,.15,6,470,.155)
        body(.135 if puff else .015,.24,191 if puff else 126,.58,"skin",-.32 if puff else .49)
    elif key in ("puffer_wind_float","bill_inhale","bill_dive"):
        span = {"bill_inhale":.34,"bill_dive":.22,"puffer_wind_float":.87}[key]
        air(0,span,175,1090,.26,span*.53,6)
        air(.03,span,1350,4040,.102,span*.48,7)
        if key=="bill_inhale":
            body(0,.32,198,.53,"wood",-.21,.14,2)
        if key=="bill_dive":
            thud(.094,76,.58)
    elif key in ("puffer_water_breach","salt_dissolve","bill_spit"):
        if key!="salt_dissolve":
            thud(0,87,.83)
            air(.018,.48,100,2640,.27,.034)
        air(.015,.64,1560,5710,.067,.055)
        bubbles(.023,.49,34,732 if key=="salt_dissolve" else 417,.27)
        if key=="bill_spit":
            body(0,.248,226,.58,"wood",.77)
    elif key.startswith("octo_"):
        heavy = key.endswith("heavy_yank")
        pull = heavy or key.endswith("pull_plug")
        span = .29 if pull or key.endswith("mucus") else .092
        air(0,span,330,2130,.23,.014)
        bubbles(.004,span,6,429,.23)
        body(.005,span+.034,219 if key.endswith("climb") else 320,.58,"skin",.58)
        if key.endswith("pop") or pull:
            body(span,.16,471,.47,"skin",-.39)
        if pull:
            thud(span,62 if heavy else 91,1)
            debris(span,.27,10,390,.38,"iron" if heavy else "wood")
        if heavy:
            body(.31,.63,124,.65,"iron")
    elif key in ("teeth_snap","bill_clack"):
        thud(.004,121,.91)
        body(0,.134,438,.74,"bone")
        body(.021,.174,258,.57,"wood")
        debris(.014,.074,5,880,.24)
        if key=="bill_clack": body(.026,.26,333,.5,"wood")
    elif key in ("plate_press","switch_latch","chest_unlock","gate_open"):
        gate = key=="gate_open"
        body(0,.116,274,.55,"wood")
        air(0,.09,970,4410,.106)
        body(.022,.13,842 if key=="plate_press" else 571,.31,"iron")
        if key=="plate_press":
            thud(.034,135,.83)
        else:
            debris(.023,.11,7,520,.26,"iron")
            body(.089,.278,219,.68,"iron")
        if gate:
            air(.066,.59,68,770,.25,.156)
            debris(.11,.35,13,162,.185,"wood")
            thud(.495,84,.95)
        if key=="chest_unlock":
            chime(.153,[74,81],.08,.56,.23)
    elif key in ("plate_timer_tick","menu_touch"):
        body(0,.095,750 if key=="plate_timer_tick" else 456,.61,"wood")
        air(0,.075,1100,4010,.114)
    elif key=="mirror_turn":
        air(.006,.59,280,2250,.19,.16)
        chime(.01,[83,78,71],.043,.68,.31)
        bubbles(.06,.26,6,808,.15)
    elif key in ("altar_save_chime","relic_found","boss_release","jelly_weak"):
        notes = {"altar_save_chime":[53,60,69,72],"relic_found":[69,76,81],
                 "boss_release":[50,57,65,69,76],"jelly_weak":[80,73,68]}[key]
        short = key in ("jelly_weak","relic_found")
        chime(0,notes,.089 if short else .174,.76 if short else 1.97,.43)
        air(0,.81,700,4100,.038,.126)
    elif key=="jelly_rise":
        # Glass resonances arrive from the far end of the vault, then a soft pressure wave.
        air(0,1.57,105,760,.16,.93,7)
        air(.18,1.44,1510,6280,.046,.99,12)
        for j,note in enumerate([49,56,61,68,73,80]):
            t = np.arange(round(SR*(1.77-.067*j)))/SR
            f = 440*2**((note-69)/12)
            phase = 2*np.pi*f*t
            window = np.sin(np.pi*t/t[-1])**(2+.41*j)
            add(.067*j,.36*window*(np.sin(phase)+.44*np.sin(1.003*phase)))
        bubbles(.63,.93,25,675,.094)
        thud(1.28,61,.64)
    elif key in ("whale_ghost_roar","bill_call"):
        span = 2.77 if key=="whale_ghost_roar" else .61
        t = np.arange(round(span*SR))/SR
        f = 49 if span>2 else 178
        freq = f*(.83+.34*np.sin(4.4*t/span)+.041*np.sin(52*t))
        p = np.cumsum(freq)*2*np.pi/SR
        x = sum(np.sin(j*p+.21*np.sin(38*t))/j**.96 for j in range(1,10))
        add(0,x*np.sin(np.pi*t/span)**1.4)
        air(.01,span,104,1120,.26,span*.32,3)
        if key=="bill_call":
            air(0,.54,290,970,.42,.098,3)
            body(.031,.42,246,.54,"wood",.21,.049)
            body(.119,.31,322,.42,"wood",.13,.019)
    elif key=="bill_swallow":
        body(.001,.25,164,.78,"skin",.89)
        bubbles(.023,.17,7,421,.205)
        thud(.174,84,.56)
    elif key in ("electric_shock","jelly_charge","jelly_arc"):
        if key=="jelly_charge":
            air(0,2.42,380,1910,.126,2.14,21)
            for at in [0,.56,1.03,1.42,1.74,2,2.19,2.33]:
                body(at,.16,590+at*117,.33+at*.092,"glass")
                air(at,.09,1760,5140,.11)
        else:
            span = .41 if key=="jelly_arc" else .126
            thud(0,83,.97)
            air(0,span,620,3900,.26)
            for at in np.cumsum(rng.uniform(.007,.043,18)):
                if at >= span: break
                air(at,.021,1770,7130,.21)
                body(at,.052,rng.uniform(375,1030),.24,"iron",.53)
            if key=="jelly_arc":
                air(0,.58,215,2810,.29)
                body(.021,.71,108,.86,"iron",.34)
    else:
        raise KeyError(key)
    return np.tanh(y[:end,None])
