// Display copy for the media controls. Store descriptions are in store-copy.js.
(() => {
  const $ = (id) => document.getElementById(id);
  const locales = ['en', 'zh_CN', 'ja', 'ko', 'es', 'fr', 'de', 'pt_BR'];
  const labels = {
    genre: ['Single-player · Pixel puzzle-platformer', '单人 · 像素解谜平台游戏', 'ひとり用 · ドット絵パズルアクション', '싱글 플레이 · 픽셀 퍼즐 플랫포머', 'Un jugador · Puzles y plataformas', 'Solo · Plateforme et réflexion', 'Einzelspieler · Puzzle-Plattformer', 'Um jogador · Plataforma e quebra-cabeças'],
    demo: ['Play the 51-room demo', '试玩 51 房网页版', '全51部屋の体験版をプレイ', '방 51개의 체험판 플레이', 'Jugar la demo de 51 salas', 'Jouer à la démo de 51 salles', 'Demo mit 51 Räumen spielen', 'Jogar a demo de 51 salas'],
    lab: ['Field lab', '形态实验台', '実験室', '실험실', 'Laboratorio', 'Labo', 'Labor', 'Laboratório'],
    ost: ['Soundtrack', '原声带', 'サウンドトラック', '사운드트랙', 'Banda sonora', 'Bande originale', 'Soundtrack', 'Trilha sonora'],
    press: ['Press kit', '媒体资料包', 'プレスキット', '프레스 키트', 'Kit de prensa', 'Kit presse', 'Pressekit', 'Kit de imprensa'],
    acts: ['Explore the six acts', '预览六幕', '六つの幕をめぐる', '여섯 막 둘러보기', 'Explora los seis actos', 'Parcourir les six actes', 'Die sechs Akte erkunden', 'Explore os seis atos'],
    forms: ['Borrowed forms', '借来的形态', '借りた姿', '빌려 온 모습', 'Formas prestadas', 'Formes empruntées', 'Geliehene Gestalten', 'Formas emprestadas'],
    mirror: ['Beyond the mirror', '镜子的另一侧', '鏡の向こう', '거울 너머', 'Al otro lado del espejo', 'De l’autre côté du miroir', 'Hinter dem Spiegel', 'Do outro lado do espelho'],
    murals: ['Wordless murals', '无字壁画', '言葉のない壁画', '말 없는 벽화', 'Murales sin palabras', 'Fresques sans paroles', 'Wortlose Wandbilder', 'Murais sem palavras'],
    trailer: ['Trailer', '预告片', '予告編', '예고편', 'Tráiler', 'Bande-annonce', 'Trailer', 'Trailer'],
    screens: ['Screenshots', '截图画廊', 'スクリーンショット', '스크린샷', 'Capturas', 'Captures', 'Screenshots', 'Capturas de tela'],
    features: ['Inside the whale', '鲸腹之中', '鯨のおなかで', '고래 속에서', 'Dentro de la ballena', 'Dans la baleine', 'Im Inneren des Wals', 'Dentro da baleia'],
    mechanics: ['Mechanics in motion', '六种机制演示', '動きで見るゲームシステム', '움직임으로 보는 게임플레이', 'Mecánicas en acción', 'Les mécaniques en mouvement', 'Spielmechanik in Bewegung', 'Mecânicas em ação'],
    hud: ['Show HUD', '展示 HUD', 'HUD を表示', 'HUD 표시', 'Mostrar HUD', 'Afficher le HUD', 'HUD anzeigen', 'Mostrar HUD'],
    close: ['Close', '关闭', '閉じる', '닫기', 'Cerrar', 'Fermer', 'Schließen', 'Fechar'],
    prev: ['Previous', '上一张', '前へ', '이전', 'Anterior', 'Précédente', 'Zurück', 'Anterior'],
    next: ['Next', '下一张', '次へ', '다음', 'Siguiente', 'Suivante', 'Weiter', 'Próxima'],
    reveal: ['Reveal spoiler', '揭开剧透保护罩', 'ネタバレを表示', '스포일러 보기', 'Revelar spoiler', 'Révéler le spoiler', 'Spoiler anzeigen', 'Revelar spoiler'],
    hide: ['Hide spoiler', '合上剧透保护罩', 'ネタバレを隠す', '스포일러 가리기', 'Ocultar spoiler', 'Masquer le spoiler', 'Spoiler verbergen', 'Ocultar spoiler'],
    store: ['Store copy', '商店文案', 'ストア用テキスト', '상점 문구', 'Texto de la tienda', 'Textes pour la boutique', 'Shoptexte', 'Textos da loja'],
    listen: ['Listen to the OST', '试听七曲原声', 'サウンドトラックを聴く', '사운드트랙 듣기', 'Escuchar la banda sonora', 'Écouter la bande originale', 'Soundtrack anhören', 'Ouvir a trilha sonora'],
    title: ['Copy title', '复制标题', 'タイトルをコピー', '제목 복사', 'Copiar título', 'Copier le titre', 'Titel kopieren', 'Copiar título'],
    hook: ['Copy tagline', '复制标语', 'キャッチコピーをコピー', '슬로건 복사', 'Copiar lema', 'Copier l’accroche', 'Slogan kopieren', 'Copiar chamada'],
    description: ['Copy description', '复制简介', '紹介文をコピー', '소개 복사', 'Copiar descripción', 'Copier le résumé', 'Kurztext kopieren', 'Copiar descrição'],
    points: ['Copy features', '复制卖点', '特徴をコピー', '특징 복사', 'Copiar características', 'Copier les points forts', 'Merkmale kopieren', 'Copiar destaques'],
    copied: ['Copied', '已复制', 'コピーしました', '복사됨', 'Copiado', 'Copié', 'Kopiert', 'Copiado'],
    protected: ['Late-game scene', '后期场景', '終盤のシーン', '후반 장면', 'Escena avanzada', 'Scène de fin de jeu', 'Späte Spielszene', 'Cena avançada'],
  };
  const clips = [
    ['01_mouth_contrast_and_shrimp_recoil', 'Shrimp recoil', '口腔与虾钳反冲', 'エビの反動', '새우 반동', 'Retroceso del camarón', 'Recul de la crevette', 'Rückstoß des Krebses', 'Recuo do camarão'],
    ['02_wall_2x2_material_matrix_demo', 'Four wall materials', '四种墙面材质', '四種類の壁', '네 가지 벽 재질', 'Cuatro tipos de pared', 'Quatre types de parois', 'Vier Wandmaterialien', 'Quatro tipos de parede'],
    ['03_puffer_acid_immunity_and_breach', 'Pufferfish breach', '河豚免酸与破水', 'フグの水面ジャンプ', '복어의 수면 도약', 'Salto del pez globo', 'Saut du poisson-globe', 'Sprung des Kugelfischs', 'Salto do baiacu'],
    ['04_octopus_ceiling_and_k17_anchor', 'Octopus anchor pull', '章鱼倒挂与拔锚', 'タコと重い錨', '문어와 무거운 닻', 'El pulpo y el ancla', 'Le poulpe et l’ancre', 'Oktopus und Anker', 'O polvo e a âncora'],
    ['05_brain_mirror_spirits_to_skeletons', 'The brain mirror', '脑中倒影', '脳の中の鏡', '뇌 속의 거울', 'El espejo del cerebro', 'Le miroir du cerveau', 'Der Spiegel im Gehirn', 'O espelho no cérebro'],
    ['06_whale_ghost_boss_chase_escape', 'Whale ghost chase', '鲸魂追逐', '鯨の亡霊との追走', '고래 유령의 추격', 'La persecución espectral', 'La poursuite du spectre', 'Flucht vor dem Walgeist', 'A perseguição do espectro'],
  ];
  const shots = [
    ['01_mouth_first_contrast', 'Daylight between the teeth', '齿间天光', '歯間に差す光', '이빨 사이의 햇빛', 'Luz entre los dientes', 'Le jour entre les dents', 'Licht zwischen den Zähnen', 'Luz entre os dentes'],
    ['02_shrimp_recoil_hitstop', 'The recoil jump', '虾钳反冲', '反動ジャンプ', '반동 점프', 'Salto por retroceso', 'Saut par recul', 'Der Rückstoßsprung', 'Salto com recuo'],
    ['03_stomach_2x2_material_puzzle', 'Four surfaces', '胃囊四材质', '四つの壁面', '네 가지 표면', 'Cuatro superficies', 'Quatre surfaces', 'Vier Oberflächen', 'Quatro superfícies'],
    ['04_puffer_acid_glide', 'Above the acid', '掠过酸池', '酸の池の上', '산성 웅덩이 위', 'Sobre el ácido', 'Au-dessus de l’acide', 'Über der Säure', 'Acima do ácido'],
    ['05_lung_deep_water_breach', 'Breaking the surface', '肺部破水', '水面を抜けて', '수면 위로', 'Salir a la superficie', 'Percer la surface', 'Durch die Wasseroberfläche', 'Rompendo a superfície'],
    ['06_heart_octopus_ceiling', 'Ceiling grip', '心室倒挂', '天井につかまる', '천장에 매달리기', 'Agarre en el techo', 'Prise au plafond', 'Halt an der Decke', 'Aderência no teto'],
    ['07_k17_heavy_anchor_yank', 'The heavy anchor', 'K17 重锚', '重い錨', '무거운 닻', 'El ancla pesada', 'La lourde ancre', 'Der schwere Anker', 'A âncora pesada'],
    ['08_ancient_mural_and_altar', 'The mural altar', '古壁画与祭坛', '壁画と祭壇', '벽화와 제단', 'El mural y el altar', 'La fresque et l’autel', 'Wandbild und Altar', 'O mural e o altar'],
    ['09_SPOILER_brain_mirror_truth', 'The brain mirror', '脑镜真相', '脳の中の鏡', '뇌 속의 거울', 'El espejo del cerebro', 'Le miroir du cerveau', 'Der Spiegel im Gehirn', 'O espelho no cérebro'],
    ['10_SPOILER_whale_ghost_chase', 'The whale gives chase', '鲸魂追逐', '鯨の追跡', '고래의 추격', 'La ballena al acecho', 'La baleine à la poursuite', 'Verfolgung durch den Wal', 'A baleia em perseguição'],
  ];
  let locale = 0;
  let hud = true;
  let current = 0;
  const unlocked = new Set();
  const ui = (key) => labels[key][locale];
  const name = (row) => row[locale + 1];
  const number = (i) => String(i + 1).padStart(2, '0');
  function image(src, width, height) {
    const img = document.createElement('img');
    Object.assign(img, { src, width, height, loading: 'lazy', alt: '' });
    return img;
  }

  const clipCards = clips.map((row, i) => {
    const gated = i >= 4;
    const card = document.createElement(gated ? 'details' : 'figure');
    const caption = document.createElement(gated ? 'summary' : 'figcaption');
    const src = 'assets/gifs/' + row[0] + '.gif';
    card.className = 'clip-card';
    card.append(caption);
    function refresh() {
      const open = !gated || card.open;
      caption.textContent = number(i) + ' / ' + (open ? name(row) : ui('protected'));
      if (gated) {
        const action = document.createElement('span');
        action.textContent = ui(open ? 'hide' : 'reveal');
        caption.append(action);
      }
      if (open && !card.querySelector('img')) card.append(image(src, 640, 360));
      if (!open) card.querySelector('img')?.remove();
    }
    if (gated) card.addEventListener('toggle', refresh);
    $('gifs').append(card);
    return refresh;
  });

  const shotPath = (i) => 'assets/screenshots/' + (hud ? 'with_hud/' : 'clean_no_hud/') + shots[i][0] + '.png';
  const blocked = (i) => i >= 8 && !unlocked.has(i);
  const shotButtons = shots.map((row, i) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'shot-card';
    const caption = document.createElement('span');
    button.append(caption);
    button.onclick = () => {
      current = i;
      // The covered thumbnail explicitly offers to reveal this scene.
      if (blocked(i)) unlocked.add(i);
      $('shotLight').showModal();
      refreshShots();
    };
    $('shots').append(button);
    return button;
  });
  function refreshShots() {
    shotButtons.forEach((button, i) => {
      let img = button.querySelector('img');
      if (blocked(i)) img?.remove();
      else {
        if (!img) {
          img = image(shotPath(i), 1920, 1080);
          button.prepend(img);
        } else if (img.getAttribute('src') !== shotPath(i)) img.src = shotPath(i);
      }
      button.classList.toggle('covered', blocked(i));
      button.lastElementChild.textContent = number(i) + ' / ' + (blocked(i) ? ui('reveal') : name(shots[i]));
    });
    const hidden = blocked(current);
    $('fullShot').hidden = hidden;
    $('unlockShot').hidden = !hidden;
    if (hidden) $('fullShot').removeAttribute('src');
    else if ($('shotLight').open) {
      $('fullShot').src = shotPath(current);
    }
    $('shotTitle').textContent = number(current) + ' / 10 · ' + (hidden ? ui('protected') : name(shots[current]));
    $('fullShot').alt = hidden ? '' : name(shots[current]);
    document.querySelectorAll('.hud-input').forEach((el) => { el.checked = hud; });
  }
  document.querySelectorAll('.hud-input').forEach((input) => {
    input.onchange = () => { hud = input.checked; refreshShots(); };
  });
  function move(step) {
    current = (current + step + shots.length) % shots.length;
    refreshShots();
  }
  $('unlockShot').onclick = () => { unlocked.add(current); refreshShots(); $('nextShot').focus(); };
  $('closeShot').onclick = () => $('shotLight').close();
  $('prevShot').onclick = () => move(-1);
  $('nextShot').onclick = () => move(1);
  $('shotLight').onkeydown = (event) => {
    if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
      event.preventDefault();
      move(event.key === 'ArrowLeft' ? -1 : 1);
    }
  };
  $('shotLight').onclose = () => { unlocked.clear(); refreshShots(); };

  window.showroom = {
    ui,
    language(id) {
      locale = locales.indexOf(id);
      document.querySelectorAll('[data-ui]').forEach((el) => { el.textContent = ui(el.dataset.ui); });
      clipCards.forEach((refresh) => refresh());
      refreshShots();
    },
  };
})();
