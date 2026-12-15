#!/usr/bin/env python3
"""Builds the public pages (home, support, privacy) in all nine app languages.

    python3 scripts/site.py OUT_DIR

OUT_DIR is a checkout of the gh-pages branch; index.html, support/ and privacy/ are rewritten.
Each page holds every language; the reader's browser language picks one, and the row at the top
switches. Without JavaScript the English text shows.
"""
import html
import os
import sys

LANGS = [("en", "English"), ("ko", "한국어"), ("ja", "日本語"), ("zh-Hant", "繁體中文"), ("de", "Deutsch"),
         ("fr", "Français"), ("es", "Español"), ("it", "Italiano"), ("pt-BR", "Português")]
ISSUES = "https://github.com/LAF-labs/health-app/issues"
UPDATED = {"en": "Last updated: December 14, 2026", "ko": "최종 수정일: 2026년 12월 14일", "ja": "最終更新日：2026年12月14日",
           "zh-Hant": "最後更新：2026 年 12 月 14 日", "de": "Zuletzt aktualisiert: 14. Dezember 2026",
           "fr": "Dernière mise à jour : 14 décembre 2026", "es": "Última actualización: 14 de diciembre de 2026",
           "it": "Ultimo aggiornamento: 14 dicembre 2026", "pt-BR": "Última atualização: 14 de dezembro de 2026"}
NAV = {"en": ("Support", "Privacy"), "ko": ("지원", "개인정보"), "ja": ("サポート", "プライバシー"), "zh-Hant": ("支援", "隱私權"),
       "de": ("Support", "Datenschutz"), "fr": ("Assistance", "Confidentialité"), "es": ("Soporte", "Privacidad"),
       "it": ("Supporto", "Privacy"), "pt-BR": ("Suporte", "Privacidade")}

# Each page: language → (title, [(heading or None, paragraph)]). "{issues}" becomes the contact link.
HOME = {
    "en": ("Haru", [(None, "Water, sleep, steps. One glance."), (None, "The essentials of your day, one screen at a time. No account, no ads. Your data stays on your iPhone.")]),
    "ko": ("Haru", [(None, "물, 수면, 걸음을 한눈에."), (None, "하루에 꼭 필요한 건강 습관만, 한 화면에 하나씩. 계정도 광고도 없고, 모든 기록은 iPhone 안에만 남아요.")]),
    "ja": ("Haru", [(None, "水分、睡眠、歩数をひと目で。"), (None, "一日に本当に必要な習慣だけを、1画面にひとつずつ。アカウントも広告もなく、記録はすべてiPhoneの中だけに残ります。")]),
    "zh-Hant": ("Haru", [(None, "喝水、睡眠、步數，一眼看完。"), (None, "只留下每天真正需要的習慣，一個畫面一件事。沒有帳號、沒有廣告，所有紀錄只留在你的 iPhone 裡。")]),
    "de": ("Haru", [(None, "Wasser, Schlaf, Schritte. Auf einen Blick."), (None, "Das Wesentliche deines Tages, ein Bildschirm nach dem anderen. Kein Konto, keine Werbung. Deine Daten bleiben auf deinem iPhone.")]),
    "fr": ("Haru", [(None, "Eau, sommeil, pas. En un coup d’œil."), (None, "L’essentiel de votre journée, un écran à la fois. Sans compte ni publicité. Vos données restent sur votre iPhone.")]),
    "es": ("Haru", [(None, "Agua, sueño, pasos. De un vistazo."), (None, "Lo esencial de tu día, una pantalla cada vez. Sin cuenta ni anuncios. Tus datos se quedan en tu iPhone.")]),
    "it": ("Haru", [(None, "Acqua, sonno, passi. A colpo d’occhio."), (None, "L’essenziale della tua giornata, una schermata alla volta. Nessun account, nessuna pubblicità. I tuoi dati restano sul tuo iPhone.")]),
    "pt-BR": ("Haru", [(None, "Água, sono, passos. Num relance."), (None, "O essencial do seu dia, uma tela de cada vez. Sem conta, sem anúncios. Seus dados ficam no seu iPhone.")]),
}

SUPPORT = {
    "en": ("Support", [
        ("Apple Health data is missing", "Open Settings › Health › Data Access & Devices › Haru and allow sleep, steps and workouts. Also check the Apple Health switch for each routine in Haru’s settings."),
        ("No reminders", "Allow notifications in Settings › Notifications › Haru. A routine whose goal is met sends no more reminders that day."),
        ("Logged by mistake", "Tap Undo on the note that appears right after logging, or tap the count next to the clock icon to see the day’s entries and remove one."),
        ("Adding a widget", "Touch and hold the Home Screen or Lock Screen, tap Edit, then Add Widget, and choose Haru. Touch and hold a routine widget to pick which routine it shows."),
        ("Contact", "Leave a note at {issues}.")]),
    "ko": ("지원", [
        ("Apple 건강 데이터가 보이지 않아요", "설정 › 건강 › 데이터 접근 및 기기 › Haru에서 수면, 걸음 수, 운동 읽기를 켜 주세요. Haru 설정에서 루틴별 Apple 건강 연동도 확인해 주세요."),
        ("알림이 오지 않아요", "설정 › 알림 › Haru에서 알림을 허용해 주세요. 그날 목표를 채운 루틴은 알림이 더 오지 않아요."),
        ("실수로 기록했어요", "기록 직후 나타나는 안내에서 실행 취소를 누르거나, 시계 아이콘 옆의 횟수를 눌러 그날 기록을 보고 지울 수 있어요."),
        ("위젯을 추가하고 싶어요", "홈 화면이나 잠금 화면을 길게 누르고 편집 › 위젯 추가에서 Haru를 고르세요. 루틴 위젯을 길게 누르면 보여 줄 루틴을 바꿀 수 있어요."),
        ("문의", "{issues}에 남겨 주세요.")]),
    "ja": ("サポート", [
        ("ヘルスケアのデータが表示されない", "設定 › ヘルスケア › データアクセスとデバイス › Haru で、睡眠・歩数・ワークアウトの読み出しをオンにしてください。Haru の設定で、項目ごとのヘルスケア連携も確認してください。"),
        ("通知が届かない", "設定 › 通知 › Haru で通知を許可してください。その日の目標を達成した項目からは、それ以上通知は届きません。"),
        ("間違えて記録した", "記録の直後に出る案内で「取り消す」をタップするか、時計アイコンの横の回数をタップしてその日の記録を開き、削除できます。"),
        ("ウィジェットを追加したい", "ホーム画面かロック画面を長押しし、編集 › ウィジェットを追加 で Haru を選んでください。ルーティンのウィジェットを長押しすると、表示する項目を変えられます。"),
        ("お問い合わせ", "{issues} からお送りください。")]),
    "zh-Hant": ("支援", [
        ("看不到 Apple 健康的資料", "請到「設定」›「健康」›「資料取用權限與裝置」› Haru，開啟睡眠、步數與體能訓練的讀取權限。也請在 Haru 設定中確認每個項目的 Apple 健康連動。"),
        ("沒有收到提醒", "請到「設定」›「通知」› Haru 允許通知。當天已達標的項目不會再提醒。"),
        ("不小心記錯了", "記錄後出現的提示中點「復原」，或點時鐘圖示旁的次數查看當天紀錄並刪除。"),
        ("新增小工具", "長按主畫面或鎖定畫面，點「編輯」›「加入小工具」，選擇 Haru。長按單一習慣小工具即可更換要顯示的項目。"),
        ("聯絡我們", "請到 {issues} 留言。")]),
    "de": ("Support", [
        ("Daten aus Apple Health fehlen", "Öffne Einstellungen › Health › Datenzugriff & Geräte › Haru und erlaube Schlaf, Schritte und Trainings. Prüfe in Harus Einstellungen auch den Apple-Health-Schalter jeder Routine."),
        ("Keine Erinnerungen", "Erlaube Mitteilungen unter Einstellungen › Mitteilungen › Haru. Eine Routine, deren Tagesziel erreicht ist, erinnert an diesem Tag nicht mehr."),
        ("Versehentlich eingetragen", "Tippe direkt danach im Hinweis auf „Widerrufen“, oder tippe auf die Anzahl neben dem Uhrsymbol, um die Einträge des Tages zu sehen und einen zu löschen."),
        ("Widget hinzufügen", "Halte den Home- oder Sperrbildschirm gedrückt, tippe auf Bearbeiten › Widget hinzufügen und wähle Haru. Halte ein Routine-Widget gedrückt, um die Routine zu wählen."),
        ("Kontakt", "Schreib uns unter {issues}.")]),
    "fr": ("Assistance", [
        ("Les données d’Apple Santé n’apparaissent pas", "Ouvrez Réglages › Santé › Accès aux données et appareils › Haru et autorisez le sommeil, les pas et les entraînements. Vérifiez aussi l’option Apple Santé de chaque routine dans les réglages de Haru."),
        ("Pas de rappels", "Autorisez les notifications dans Réglages › Notifications › Haru. Une routine dont l’objectif du jour est atteint n’envoie plus de rappel ce jour-là."),
        ("Ajouté par erreur", "Touchez Annuler dans la note qui apparaît juste après, ou touchez le nombre à côté de l’icône d’horloge pour voir les entrées du jour et en supprimer une."),
        ("Ajouter un widget", "Maintenez le doigt sur l’écran d’accueil ou l’écran verrouillé, touchez Modifier › Ajouter un widget, puis choisissez Haru. Maintenez le doigt sur un widget de routine pour choisir laquelle afficher."),
        ("Contact", "Écrivez-nous sur {issues}.")]),
    "es": ("Soporte", [
        ("No aparecen datos de Apple Salud", "Abre Ajustes › Salud › Acceso a datos y dispositivos › Haru y permite sueño, pasos y entrenamientos. Revisa también el interruptor de Apple Salud de cada rutina en los ajustes de Haru."),
        ("No llegan recordatorios", "Permite las notificaciones en Ajustes › Notificaciones › Haru. Una rutina que ya cumplió su meta del día no envía más recordatorios ese día."),
        ("Lo registré por error", "Toca Deshacer en el aviso que aparece justo después, o toca el recuento junto al icono del reloj para ver los registros del día y borrar uno."),
        ("Añadir un widget", "Mantén pulsada la pantalla de inicio o la pantalla bloqueada, toca Editar › Añadir widget y elige Haru. Mantén pulsado un widget de rutina para elegir cuál muestra."),
        ("Contacto", "Escríbenos en {issues}.")]),
    "it": ("Supporto", [
        ("Non vedo i dati di Apple Salute", "Apri Impostazioni › Salute › Accesso ai dati e dispositivi › Haru e consenti sonno, passi e allenamenti. Controlla anche l’interruttore Apple Salute di ogni routine nelle impostazioni di Haru."),
        ("Non arrivano promemoria", "Consenti le notifiche in Impostazioni › Notifiche › Haru. Una routine che ha raggiunto l’obiettivo del giorno non invia altri promemoria quel giorno."),
        ("Ho registrato per sbaglio", "Tocca Annulla nell’avviso che compare subito dopo, oppure tocca il conteggio accanto all’icona dell’orologio per vedere le voci del giorno ed eliminarne una."),
        ("Aggiungere un widget", "Tieni premuto sulla schermata Home o di blocco, tocca Modifica › Aggiungi widget e scegli Haru. Tieni premuto un widget routine per scegliere quale mostrare."),
        ("Contatti", "Scrivici su {issues}.")]),
    "pt-BR": ("Suporte", [
        ("Os dados do Apple Saúde não aparecem", "Abra Ajustes › Saúde › Acesso a Dados e Dispositivos › Haru e permita sono, passos e treinos. Confira também a opção Apple Saúde de cada rotina nos ajustes do Haru."),
        ("Os lembretes não chegam", "Permita notificações em Ajustes › Notificações › Haru. Uma rotina que já bateu a meta do dia não envia mais lembretes naquele dia."),
        ("Registrei sem querer", "Toque em Desfazer no aviso que aparece logo depois, ou toque na contagem ao lado do ícone de relógio para ver os registros do dia e apagar um."),
        ("Adicionar um widget", "Toque e segure a Tela de Início ou a Tela Bloqueada, toque em Editar › Adicionar Widget e escolha Haru. Toque e segure um widget de rotina para escolher qual ele mostra."),
        ("Contato", "Escreva para nós em {issues}.")]),
}

PRIVACY = {
    "en": ("Privacy Policy", [
        (None, "Haru keeps your health data on your iPhone."),
        ("What Haru reads", "With your permission, Haru reads sleep, step count, walking and running distance, and workouts from Apple Health to show your day."),
        ("What Haru writes", "With your permission, Haru saves the water you log, runs you add by hand, and sleep times you adjust to Apple Health."),
        ("Where data is stored", "Everything you log in Haru is stored only on your device. Haru has no account, no server, no analytics, no advertising and no third-party SDKs. Haru never sends your data anywhere, and Apple Health data is never used for marketing or sold."),
        ("Widgets", "Haru’s widgets show a short summary of today that Haru keeps in a space shared only with its own widgets, on your device."),
        ("Notifications", "Reminder times are scheduled locally on your device."),
        ("Deleting your data", "Settings › Erase all records in Haru, or deleting the app, removes everything Haru stored. Data Haru wrote to Apple Health can be removed in the Health app."),
        ("Contact", "{issues}")]),
    "ko": ("개인정보 처리방침", [
        (None, "Haru는 건강 데이터를 사용자의 iPhone 안에만 보관합니다."),
        ("읽는 정보", "사용자가 허용하면 Apple 건강에서 수면, 걸음 수, 걷기·달리기 거리, 운동 기록을 읽어 하루를 보여 줍니다."),
        ("쓰는 정보", "사용자가 허용하면 기록한 물, 직접 추가한 러닝, 조정한 수면 시간을 Apple 건강에 저장합니다."),
        ("저장 위치", "Haru에서 기록한 모든 정보는 기기에만 저장됩니다. 계정, 서버, 분석 도구, 광고, 외부 SDK가 없으며 어떤 데이터도 외부로 보내지 않습니다. Apple 건강 데이터는 마케팅에 쓰이거나 판매되지 않습니다."),
        ("위젯", "Haru 위젯은 Haru가 기기 안, 자기 위젯과만 공유하는 공간에 둔 오늘의 짧은 요약을 보여 줍니다."),
        ("알림", "알림 시간은 기기 안에서만 예약됩니다."),
        ("데이터 삭제", "Haru 설정의 모든 기록 지우기나 앱 삭제로 Haru가 저장한 모든 정보가 지워집니다. Haru가 Apple 건강에 쓴 데이터는 건강 앱에서 지울 수 있습니다."),
        ("문의", "{issues}")]),
    "ja": ("プライバシーポリシー", [
        (None, "Haru は健康データをお使いの iPhone の中だけに保管します。"),
        ("読み取る情報", "許可いただいた場合、一日の様子を表示するために、ヘルスケアから睡眠、歩数、ウォーキング・ランニングの距離、ワークアウトを読み取ります。"),
        ("書き込む情報", "許可いただいた場合、記録した水分、手動で追加したラン、調整した睡眠時間をヘルスケアに保存します。"),
        ("保存場所", "Haru で記録したすべての情報はデバイスにのみ保存されます。アカウント、サーバ、分析ツール、広告、外部 SDK はなく、データを外部に送信することはありません。ヘルスケアのデータがマーケティングに使われたり販売されたりすることはありません。"),
        ("ウィジェット", "Haru のウィジェットは、Haru がデバイス内で自分のウィジェットとだけ共有する場所に置いた、今日の短い要約を表示します。"),
        ("通知", "通知時刻はデバイス内でのみ設定されます。"),
        ("データの削除", "Haru の設定で「すべての記録を消去」を行うか、アプリを削除すると、Haru が保存した情報はすべて消去されます。Haru がヘルスケアに書き込んだデータはヘルスケア App で削除できます。"),
        ("お問い合わせ", "{issues}")]),
    "zh-Hant": ("隱私權政策", [
        (None, "Haru 只把你的健康資料留在你的 iPhone 裡。"),
        ("讀取的資料", "經你允許後，Haru 會從 Apple 健康讀取睡眠、步數、步行與跑步距離及體能訓練，用來顯示你的一天。"),
        ("寫入的資料", "經你允許後，Haru 會將你記錄的喝水、手動新增的跑步及調整過的睡眠時間存入 Apple 健康。"),
        ("儲存位置", "你在 Haru 記錄的一切都只存在你的裝置上。Haru 沒有帳號、伺服器、分析工具、廣告或第三方 SDK，不會把任何資料傳送出去。Apple 健康的資料絕不會用於行銷或出售。"),
        ("小工具", "Haru 小工具顯示的是今天的簡短摘要，由 Haru 存放在裝置上只與自己的小工具共用的空間。"),
        ("通知", "提醒時間只在你的裝置上排程。"),
        ("刪除資料", "在 Haru 設定中「清除所有紀錄」，或刪除 App，即可清除 Haru 儲存的所有資料。Haru 寫入 Apple 健康的資料可在「健康」App 中刪除。"),
        ("聯絡我們", "{issues}")]),
    "de": ("Datenschutzerklärung", [
        (None, "Haru behält deine Gesundheitsdaten auf deinem iPhone."),
        ("Was Haru liest", "Mit deiner Erlaubnis liest Haru Schlaf, Schritte, Geh- und Laufstrecke sowie Trainings aus Apple Health, um deinen Tag zu zeigen."),
        ("Was Haru schreibt", "Mit deiner Erlaubnis speichert Haru das Wasser, das du einträgst, von Hand hinzugefügte Läufe und angepasste Schlafzeiten in Apple Health."),
        ("Wo die Daten liegen", "Alles, was du in Haru einträgst, wird nur auf deinem Gerät gespeichert. Haru hat kein Konto, keinen Server, keine Analyse, keine Werbung und keine SDKs von Dritten. Haru sendet deine Daten nirgendwohin, und Daten aus Apple Health werden nie für Werbung genutzt oder verkauft."),
        ("Widgets", "Harus Widgets zeigen eine kurze Übersicht über heute, die Haru auf deinem Gerät in einem Bereich ablegt, den nur seine eigenen Widgets lesen."),
        ("Mitteilungen", "Erinnerungen werden nur auf deinem Gerät geplant."),
        ("Daten löschen", "Einstellungen › Alle Einträge löschen in Haru oder das Löschen der App entfernt alles, was Haru gespeichert hat. Was Haru in Apple Health geschrieben hat, kannst du in der Health-App löschen."),
        ("Kontakt", "{issues}")]),
    "fr": ("Politique de confidentialité", [
        (None, "Haru garde vos données de santé sur votre iPhone."),
        ("Ce que Haru lit", "Avec votre autorisation, Haru lit dans Apple Santé le sommeil, le nombre de pas, la distance de marche et de course, et les entraînements, pour afficher votre journée."),
        ("Ce que Haru écrit", "Avec votre autorisation, Haru enregistre dans Apple Santé l’eau que vous notez, les courses ajoutées à la main et les heures de sommeil ajustées."),
        ("Où sont les données", "Tout ce que vous enregistrez dans Haru reste uniquement sur votre appareil. Haru n’a ni compte, ni serveur, ni outil d’analyse, ni publicité, ni SDK tiers. Haru n’envoie jamais vos données, et les données d’Apple Santé ne sont jamais utilisées à des fins marketing ni vendues."),
        ("Widgets", "Les widgets de Haru affichent un court résumé du jour, que Haru conserve sur votre appareil dans un espace partagé uniquement avec ses propres widgets."),
        ("Notifications", "Les rappels sont programmés localement sur votre appareil."),
        ("Supprimer vos données", "Réglages › Effacer toutes les données dans Haru, ou la suppression de l’app, efface tout ce que Haru a enregistré. Les données que Haru a écrites dans Apple Santé peuvent être supprimées dans l’app Santé."),
        ("Contact", "{issues}")]),
    "es": ("Política de privacidad", [
        (None, "Haru guarda tus datos de salud en tu iPhone."),
        ("Qué lee Haru", "Con tu permiso, Haru lee de Apple Salud el sueño, los pasos, la distancia caminando y corriendo y los entrenamientos, para mostrar tu día."),
        ("Qué escribe Haru", "Con tu permiso, Haru guarda en Apple Salud el agua que registras, las carreras que añades a mano y las horas de sueño que ajustas."),
        ("Dónde se guardan los datos", "Todo lo que registras en Haru se guarda solo en tu dispositivo. Haru no tiene cuenta, servidor, analítica, publicidad ni SDK de terceros. Haru nunca envía tus datos a ningún sitio, y los datos de Apple Salud nunca se usan para marketing ni se venden."),
        ("Widgets", "Los widgets de Haru muestran un breve resumen del día que Haru guarda en tu dispositivo, en un espacio que solo comparte con sus propios widgets."),
        ("Notificaciones", "Los recordatorios se programan solo en tu dispositivo."),
        ("Borrar tus datos", "Ajustes › Borrar todos los registros en Haru, o eliminar la app, borra todo lo que Haru guardó. Los datos que Haru escribió en Apple Salud se pueden borrar en la app Salud."),
        ("Contacto", "{issues}")]),
    "it": ("Informativa sulla privacy", [
        (None, "Haru conserva i tuoi dati sulla salute sul tuo iPhone."),
        ("Cosa legge Haru", "Con il tuo permesso, Haru legge da Apple Salute sonno, passi, distanza a piedi e di corsa e allenamenti, per mostrare la tua giornata."),
        ("Cosa scrive Haru", "Con il tuo permesso, Haru salva in Apple Salute l’acqua che registri, le corse aggiunte a mano e gli orari di sonno che modifichi."),
        ("Dove sono i dati", "Tutto ciò che registri in Haru resta solo sul tuo dispositivo. Haru non ha account, server, strumenti di analisi, pubblicità né SDK di terze parti. Haru non invia mai i tuoi dati, e i dati di Apple Salute non vengono mai usati per il marketing né venduti."),
        ("Widget", "I widget di Haru mostrano un breve riepilogo della giornata che Haru conserva sul dispositivo, in uno spazio condiviso solo con i propri widget."),
        ("Notifiche", "I promemoria vengono programmati solo sul tuo dispositivo."),
        ("Eliminare i dati", "Impostazioni › Cancella tutti i dati in Haru, oppure eliminare l’app, rimuove tutto ciò che Haru ha salvato. I dati scritti da Haru in Apple Salute si possono eliminare nell’app Salute."),
        ("Contatti", "{issues}")]),
    "pt-BR": ("Política de Privacidade", [
        (None, "O Haru mantém seus dados de saúde no seu iPhone."),
        ("O que o Haru lê", "Com sua permissão, o Haru lê do Apple Saúde sono, passos, distância de caminhada e corrida e treinos, para mostrar seu dia."),
        ("O que o Haru grava", "Com sua permissão, o Haru salva no Apple Saúde a água que você registra, as corridas adicionadas à mão e os horários de sono ajustados."),
        ("Onde os dados ficam", "Tudo o que você registra no Haru fica apenas no seu aparelho. O Haru não tem conta, servidor, análise, anúncios nem SDKs de terceiros. O Haru nunca envia seus dados para lugar nenhum, e os dados do Apple Saúde nunca são usados para marketing nem vendidos."),
        ("Widgets", "Os widgets do Haru mostram um breve resumo do dia, que o Haru guarda no seu aparelho em um espaço compartilhado só com os próprios widgets."),
        ("Notificações", "Os lembretes são agendados apenas no seu aparelho."),
        ("Apagar seus dados", "Ajustes › Apagar todos os registros no Haru, ou apagar o app, remove tudo o que o Haru guardou. Os dados que o Haru gravou no Apple Saúde podem ser apagados no app Saúde."),
        ("Contato", "{issues}")]),
}

STYLE = """:root{color-scheme:dark}body{margin:0;background:#080D17;color:#F3F5FF;font:17px/1.6 -apple-system,BlinkMacSystemFont,"Inter",system-ui,sans-serif}
main{max-width:640px;margin:0 auto;padding:48px 24px 96px}h1{font-weight:300;font-size:40px;letter-spacing:-1px;margin:40px 0 8px}
h2{font-weight:500;font-size:18px;margin:40px 0 8px}p{color:#C9D1E3}.m{color:#929CB1;font-size:15px}a{color:#A9C4FF}
.langs{display:flex;flex-wrap:wrap;gap:4px 16px;font-size:14px}.langs a{color:#929CB1;text-decoration:none}.langs a.on{color:#F3F5FF}
nav{margin-top:56px;font-size:15px}nav a{margin-right:20px}section{display:none}section.on{display:block}
html:not(.js) section[lang=en]{display:block}"""

SCRIPT = """document.documentElement.classList.add('js');
(function(){var codes=%s,q=new URLSearchParams(location.search).get('lang'),pick='en';
var want=q?[q]:(navigator.languages||[navigator.language||'en']);
outer:for(var i=0;i<want.length;i++){var w=want[i].toLowerCase();
 for(var j=0;j<codes.length;j++){var c=codes[j].toLowerCase();if(w===c||w.split('-')[0]===c.split('-')[0]&&(c!=='zh-hant'||/hant|tw|hk|mo/.test(w))){pick=codes[j];break outer;}}}
function show(c){document.querySelectorAll('section').forEach(function(s){s.classList.toggle('on',s.lang===c)});
 document.querySelectorAll('.langs a').forEach(function(a){a.classList.toggle('on',a.dataset.l===c)});document.documentElement.lang=c;}
document.addEventListener('DOMContentLoaded',function(){show(pick);document.querySelectorAll('.langs a').forEach(function(a){
 a.addEventListener('click',function(e){e.preventDefault();show(a.dataset.l);history.replaceState(null,'','?lang='+a.dataset.l);});});});})();"""


def page(name, content, dated):
    codes = [c for c, _ in LANGS]
    langs = "".join(f'<a href="?lang={c}" data-l="{c}" lang="{c}">{html.escape(n)}</a>' for c, n in LANGS)
    sections = []
    for c in codes:
        title, parts = content[c]
        body = [f"<h1>{html.escape(title)}</h1>"]
        if dated:
            body.append(f'<p class="m">{html.escape(UPDATED[c])}</p>')
        for head, para in parts:
            if head:
                body.append(f"<h2>{html.escape(head)}</h2>")
            text = html.escape(para).replace("{issues}", f'<a href="{ISSUES}">github.com/LAF-labs/health-app/issues</a>')
            body.append(f"<p>{text}</p>")
        sup, priv = NAV[c]
        body.append(f'<nav><a href="/health-app/">Haru</a><a href="/health-app/support/?lang={c}">{html.escape(sup)}</a>'
                    f'<a href="/health-app/privacy/?lang={c}">{html.escape(priv)}</a></nav>')
        sections.append(f'<section lang="{c}">{"".join(body)}</section>')
    title = {"home": "Haru", "support": "Haru Support", "privacy": "Haru Privacy Policy"}[name]
    return (f'<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            f"<title>{title}</title><style>{STYLE}</style><script>{SCRIPT % (codes,)}</script></head>"
            f'<body><main><div class="langs">{langs}</div>{"".join(sections)}</main></body></html>\n')


def main():
    out = sys.argv[1]
    for name, content, path, dated in [("home", HOME, "index.html", False), ("support", SUPPORT, "support/index.html", False),
                                       ("privacy", PRIVACY, "privacy/index.html", True)]:
        assert set(content) == {c for c, _ in LANGS}, name
        os.makedirs(os.path.dirname(os.path.join(out, path)) or out, exist_ok=True)
        with open(os.path.join(out, path), "w") as f:
            f.write(page(name, content, dated))


if __name__ == "__main__":
    main()
