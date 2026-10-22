// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

struct AgentConnectionStrings {
    enum Key: Int, CaseIterable {
        case title, refresh, disabled, notFound, noData, ready, checking, unreadable, invalid, offline, unauthorized, stale
        case local, usageOnly, readOnly, separate, chooseFolder, defaultFolder, port, requests, quotas, lastRead, done, noLimits, partial
    }
    let language: AppLanguage
    subscript(_ key: Key) -> String { Self.catalog[language]![key.rawValue] }
    func status(_ health: AgentConnectionHealth) -> String {
        let key: Key
        switch health {
        case .disabled: key = .disabled
        case .notFound: key = .notFound
        case .noData: key = .noData
        case .ready: key = .ready
        case .checking: key = .checking
        case .unreadable: key = .unreadable
        case .invalid: key = .invalid
        case .offline: key = .offline
        case .unauthorized: key = .unauthorized
        case .stale: key = .stale
        case .partial: key = .partial
        }
        return self[key]
    }
    static let catalog: [AppLanguage: [String]] = [
        .enUS: ["Connections", "Check again", "Off", "Not found", "No usage yet", "Available", "Checking…", "Cannot read", "Unsupported response or port", "Offline", "Access denied", "Old reading", "Local logs", "Usage only · no task status", "Read only", "Separate scope · excluded from local totals", "Choose Gemini folder…", "Use default folder", "Port", "Recent requests", "Allowance windows", "Last read", "Done", "Allowance not reported", "Partially available"],
        .zhHans: ["接入中心", "重新检测", "已关闭", "未发现", "暂无用量", "可用", "检测中…", "无法读取", "响应或端口无效", "未连接", "访问受限", "旧读数", "本地日志", "仅统计用量 · 不推断任务状态", "只读", "独立统计 · 未计入本地合计", "选择 Gemini 目录…", "使用默认目录", "端口", "最近请求", "额度窗口", "最近读取", "完成", "来源未报告额度", "部分可用"],
        .zhTW: ["接入中心", "重新偵測", "已關閉", "未發現", "暫無用量", "可用", "偵測中…", "無法讀取", "回應或連接埠無效", "未連線", "存取受限", "舊讀數", "本機日誌", "僅統計用量 · 不推斷任務狀態", "唯讀", "獨立統計 · 未計入本機合計", "選擇 Gemini 目錄…", "使用預設目錄", "連接埠", "最近請求", "額度視窗", "最近讀取", "完成", "來源未報告額度", "部分可用"],
        .zhHK: ["接入中心", "重新偵測", "已關閉", "未發現", "暫無用量", "可用", "偵測中…", "無法讀取", "回應或連接埠無效", "未連線", "存取受限", "舊讀數", "本機日誌", "僅統計用量 · 不推斷任務狀態", "唯讀", "獨立統計 · 未計入本機合計", "選擇 Gemini 目錄…", "使用預設目錄", "連接埠", "最近請求", "額度時段", "最近讀取", "完成", "來源未報告額度", "部分可用"],
        .ptBR: ["Conexões", "Verificar novamente", "Desativado", "Não encontrado", "Sem uso ainda", "Disponível", "Verificando…", "Não foi possível ler", "Resposta ou porta inválida", "Desconectado", "Acesso negado", "Leitura antiga", "Registros locais", "Apenas uso · sem estado da tarefa", "Somente leitura", "Escopo separado · excluído dos totais locais", "Escolher pasta Gemini…", "Usar pasta padrão", "Porta", "Solicitações recentes", "Janelas de cota", "Última leitura", "Concluído", "Cota não informada", "Parcialmente disponível"],
        .es: ["Conexiones", "Volver a comprobar", "Desactivado", "No encontrado", "Sin uso todavía", "Disponible", "Comprobando…", "No se puede leer", "Respuesta o puerto no válido", "Sin conexión", "Acceso denegado", "Lectura antigua", "Registros locales", "Solo uso · sin estado de tarea", "Solo lectura", "Ámbito separado · excluido de los totales locales", "Elegir carpeta Gemini…", "Usar carpeta predeterminada", "Puerto", "Solicitudes recientes", "Ventanas de cuota", "Última lectura", "Listo", "Cuota no informada", "Parcialmente disponible"],
        .sk: ["Pripojenia", "Skontrolovať znova", "Vypnuté", "Nenájdené", "Zatiaľ bez využitia", "Dostupné", "Kontroluje sa…", "Nedá sa prečítať", "Neplatná odpoveď alebo port", "Odpojené", "Prístup zamietnutý", "Starý údaj", "Lokálne záznamy", "Iba využitie · bez stavu úlohy", "Iba na čítanie", "Samostatné údaje · mimo lokálnych súčtov", "Vybrať priečinok Gemini…", "Použiť predvolený priečinok", "Port", "Nedávne požiadavky", "Okná kvóty", "Posledné čítanie", "Hotovo", "Kvóta nebola oznámená", "Čiastočne dostupné"],
        .de: ["Verbindungen", "Erneut prüfen", "Aus", "Nicht gefunden", "Noch keine Nutzung", "Verfügbar", "Wird geprüft…", "Nicht lesbar", "Ungültige Antwort oder Port", "Offline", "Zugriff verweigert", "Alter Messwert", "Lokale Protokolle", "Nur Nutzung · kein Aufgabenstatus", "Nur lesen", "Separater Bereich · nicht in lokalen Summen", "Gemini-Ordner wählen…", "Standardordner verwenden", "Port", "Letzte Anfragen", "Kontingentfenster", "Zuletzt gelesen", "Fertig", "Kein Kontingent gemeldet", "Teilweise verfügbar"],
        .fr: ["Connexions", "Vérifier à nouveau", "Désactivé", "Introuvable", "Aucune utilisation", "Disponible", "Vérification…", "Lecture impossible", "Réponse ou port invalide", "Hors ligne", "Accès refusé", "Ancienne mesure", "Journaux locaux", "Utilisation seule · sans état de tâche", "Lecture seule", "Périmètre distinct · exclu des totaux locaux", "Choisir le dossier Gemini…", "Utiliser le dossier par défaut", "Port", "Requêtes récentes", "Fenêtres de quota", "Dernière lecture", "Terminé", "Quota non communiqué", "Partiellement disponible"],
        .it: ["Connessioni", "Ricontrolla", "Disattivato", "Non trovato", "Nessun utilizzo", "Disponibile", "Controllo…", "Lettura impossibile", "Risposta o porta non valida", "Non connesso", "Accesso negato", "Lettura precedente", "Registri locali", "Solo utilizzo · nessuno stato attività", "Sola lettura", "Ambito separato · escluso dai totali locali", "Scegli cartella Gemini…", "Usa cartella predefinita", "Porta", "Richieste recenti", "Finestre quota", "Ultima lettura", "Fine", "Quota non comunicata", "Parzialmente disponibile"],
        .ru: ["Подключения", "Проверить снова", "Выключено", "Не найдено", "Данных пока нет", "Доступно", "Проверка…", "Ошибка чтения", "Неверный ответ или порт", "Нет подключения", "Доступ запрещён", "Старые данные", "Локальные журналы", "Только расход · без статуса задачи", "Только чтение", "Отдельная область · вне локальных итогов", "Выбрать папку Gemini…", "Папка по умолчанию", "Порт", "Последние запросы", "Окна квоты", "Последнее чтение", "Готово", "Квота не сообщена", "Частично доступно"],
        .tr: ["Bağlantılar", "Yeniden denetle", "Kapalı", "Bulunamadı", "Henüz kullanım yok", "Kullanılabilir", "Denetleniyor…", "Okunamıyor", "Geçersiz yanıt veya bağlantı noktası", "Çevrimdışı", "Erişim reddedildi", "Eski okuma", "Yerel günlükler", "Yalnızca kullanım · görev durumu yok", "Salt okunur", "Ayrı kapsam · yerel toplamlara dahil değil", "Gemini klasörü seç…", "Varsayılan klasörü kullan", "Bağlantı noktası", "Son istekler", "Kota aralıkları", "Son okuma", "Bitti", "Kota bildirilmedi", "Kısmen kullanılabilir"],
        .ja: ["接続", "再確認", "オフ", "見つかりません", "使用量なし", "利用可能", "確認中…", "読み取れません", "応答またはポートが無効", "未接続", "アクセス拒否", "古い測定値", "ローカルログ", "使用量のみ · タスク状態は推定しません", "読み取り専用", "別集計 · ローカル合計に含めません", "Gemini フォルダを選択…", "既定のフォルダを使用", "ポート", "最近のリクエスト", "利用枠の期間", "最終読み取り", "完了", "利用枠の報告なし", "一部利用可能"],
        .ko: ["연결", "다시 확인", "꺼짐", "찾을 수 없음", "사용량 없음", "사용 가능", "확인 중…", "읽을 수 없음", "응답 또는 포트가 잘못됨", "연결 안 됨", "접근 거부됨", "이전 측정값", "로컬 로그", "사용량만 · 작업 상태 추정 안 함", "읽기 전용", "별도 집계 · 로컬 합계에서 제외", "Gemini 폴더 선택…", "기본 폴더 사용", "포트", "최근 요청", "할당량 기간", "최근 읽기", "완료", "할당량 보고 없음", "일부 사용 가능"],
        .uk: ["Підключення", "Перевірити знову", "Вимкнено", "Не знайдено", "Даних ще немає", "Доступно", "Перевірка…", "Не вдалося прочитати", "Неприпустима відповідь або порт", "Немає з’єднання", "Доступ заборонено", "Старі дані", "Локальні журнали", "Лише витрати · без стану завдання", "Лише читання", "Окрема область · поза локальними підсумками", "Вибрати папку Gemini…", "Типова папка", "Порт", "Останні запити", "Вікна квоти", "Останнє читання", "Готово", "Квоту не повідомлено", "Частково доступно"]
    ]
}
