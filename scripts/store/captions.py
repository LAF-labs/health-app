# Store screenshot headlines, per screen, per language. "\n" breaks the line.
ORDER = ["water", "sleep", "walk", "run", "workout", "routine", "walk-insights", "calendar"]
C = {
"en": ["Your whole day,\nat a glance", "Last night's sleep,\nas a moon", "Every step\nlights the way", "Your run draws\nits own route", "A heart that fills\nas you train", "Habits,\none tap each", "Your week,\nbeautifully clear", "A month of rings\nto keep you going"],
"ko": ["하루의 건강을\n한눈에", "지난밤 잠은\n달로 떠올라요", "걸을수록\n발자국이 빛나요", "달린 길이\n그대로 그려져요", "운동할수록\n하트가 차올라요", "습관은\n한 번의 탭으로", "한 주의 흐름을\n선명하게", "한 달의 기록이\n고리로 남아요"],
"ja": ["一日の健康を\nひと目で", "昨夜の眠りが\n月になる", "歩くたびに\n足あとが光る", "走った道が\nそのまま描かれる", "動くほど\nハートが満ちる", "習慣は\nワンタップで", "一週間の流れを\nくっきりと", "ひと月の記録が\nリングに残る"],
"zh-Hant": ["一天的健康\n一眼看清", "昨晚的睡眠\n化成一輪明月", "每走一步\n腳印就亮起", "跑過的路線\n自動畫出來", "越運動\n愛心越滿", "好習慣\n一點就完成", "一週的變化\n清清楚楚", "整個月的紀錄\n化成圓環"],
"de": ["Dein ganzer Tag\nauf einen Blick", "Dein Schlaf\nals leuchtender Mond", "Jeder Schritt\nleuchtet auf", "Dein Lauf zeichnet\nseine Route", "Ein Herz, das sich\nmit Training füllt", "Gewohnheiten\nmit einem Tipp", "Deine Woche,\nklar und schön", "Ein Monat voller\nRinge, die motivieren"],
"fr": ["Toute votre journée\nd’un coup d’œil", "Votre nuit\nen forme de lune", "Chaque pas\ns’illumine", "Votre course\ndessine son tracé", "Un cœur qui se remplit\nà chaque effort", "Vos habitudes,\nd’un seul geste", "Votre semaine,\nlimpide", "Un mois d’anneaux\npour garder le cap"],
"es": ["Todo tu día\nde un vistazo", "Tu sueño de anoche,\nconvertido en luna", "Cada paso\nse ilumina", "Tu carrera dibuja\nsu propia ruta", "Un corazón que se llena\ncuando entrenas", "Tus hábitos,\ncon un toque", "Tu semana,\nclara y bonita", "Un mes de anillos\npara seguir"],
"it": ["Tutta la giornata\na colpo d’occhio", "Il sonno di stanotte\ndiventa una luna", "Ogni passo\nsi illumina", "La tua corsa\ndisegna il percorso", "Un cuore che si riempie\nquando ti alleni", "Le abitudini,\ncon un tocco", "La tua settimana,\nchiara e bella", "Un mese di anelli\nper non mollare"],
"pt-BR": ["Seu dia inteiro\nnum só olhar", "Seu sono de ontem\nvira uma lua", "Cada passo\nse ilumina", "Sua corrida desenha\no próprio trajeto", "Um coração que enche\nquando você treina", "Hábitos\ncom um toque", "Sua semana,\nclara e bonita", "Um mês de anéis\npara seguir firme"],
}
