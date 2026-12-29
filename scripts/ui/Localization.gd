# Localization — fa/en string service (autoload "L").
#
# Persian is the default locale (target stores: Cafe Bazaar / Myket).
# All UI text goes through L.tr(key); numbers through L.num().
# Errors reported by the rules engine map through L.err(code).
# Locale changes are persisted via SaveManager and broadcast
# with `locale_changed` so every open screen can rebuild itself.
extends Node

signal locale_changed(locale: String)

const DEFAULT_LOCALE := "fa"

var locale: String = DEFAULT_LOCALE

const STRINGS := {
        # ------------------------------------------------------------ general
        "app_title": {"fa": "WALL TACTICS", "en": "WALL TACTICS"},
        "app_tagline": {"fa": "استراتژی دیوار و مهره", "en": "Wall & Pawn Strategy"},
        "ok": {"fa": "باشه", "en": "OK"},
        "cancel": {"fa": "لغو", "en": "Cancel"},
        "confirm": {"fa": "تأیید", "en": "Confirm"},
        "yes": {"fa": "بله", "en": "Yes"},
        "no": {"fa": "خیر", "en": "No"},
        "on": {"fa": "روشن", "en": "On"},
        "off": {"fa": "خاموش", "en": "Off"},
        "back": {"fa": "بازگشت", "en": "Back"},
        "close": {"fa": "بستن", "en": "Close"},
        "language_fa": {"fa": "فارسی", "en": "فارسی"},
        "language_en": {"fa": "English", "en": "English"},

        # ------------------------------------------------------------ players
        "player_1": {"fa": "بازیکن ۱", "en": "Player 1"},
        "player_2": {"fa": "بازیکن ۲", "en": "Player 2"},
        "player_red": {"fa": "قرمز", "en": "Red"},
        "player_blue": {"fa": "آبی", "en": "Blue"},
        "red_player": {"fa": "مهره قرمز", "en": "Red pawn"},
        "blue_player": {"fa": "مهره آبی", "en": "Blue pawn"},
        "you": {"fa": "شما", "en": "You"},
        "computer": {"fa": "رایانه", "en": "Computer"},
        "ai": {"fa": "هوش مصنوعی", "en": "AI"},
        "human": {"fa": "انسان", "en": "Human"},

        # ------------------------------------------------------------- menu
        "menu_play_ai": {"fa": "مبارزه با رایانه", "en": "Play vs Computer"},
        "menu_two_players": {"fa": "بازی دونفره", "en": "Two Players"},
        "menu_play_online": {"fa": "بازی آنلاین", "en": "Play Online"},
        "coming_soon": {"fa": "به‌زودی", "en": "Coming Soon"},
        "menu_stats": {"fa": "آمار", "en": "Stats"},
        "menu_settings": {"fa": "تنظیمات", "en": "Settings"},
        "menu_how_to": {"fa": "راهنما", "en": "How to Play"},
        "menu_level": {"fa": "سطح", "en": "Level"},
        "menu_points": {"fa": "امتیاز", "en": "Points"},
        "menu_record": {"fa": "رکورد", "en": "Record"},
        "menu_wins": {"fa": "بردها", "en": "Wins"},
        "menu_streak": {"fa": "برد متوالی", "en": "Streak"},
        "menu_best_streak": {"fa": "بهترین رکورد برد", "en": "Best streak"},
        "menu_next_level": {"fa": "تا سطح بعدی", "en": "to next level"},

        # ------------------------------------------------------- modes (stage 3)
        "menu_classic": {"fa": "بازی کلاسیک", "en": "Classic Game"},
        "menu_classic_sub": {"fa": "قوانین استاندارد، بدون برگشت", "en": "Standard rules, no undo"},
        "menu_play_ai_sub": {"fa": "سه درجه سختی", "en": "Three difficulty levels"},
        "menu_two_players_sub": {"fa": "روی یک گوشی", "en": "On one device"},
        "menu_training": {"fa": "آموزش تعاملی", "en": "Training"},
        "menu_training_sub": {"fa": "یادگیری گام‌به‌گام", "en": "Step-by-step lessons"},
        "menu_challenge": {"fa": "چالش‌ها", "en": "Challenges"},
        "menu_challenge_sub": {"fa": "موقعیت‌های خاص", "en": "Special positions"},
        "btn_continue": {"fa": "ادامه بازی ناتمام", "en": "Continue Game"},
        "picker_difficulty_title": {"fa": "درجه سختی را انتخاب کن", "en": "Choose a difficulty"},
        "mode_classic": {"fa": "بازی کلاسیک", "en": "Classic"},
        "mode_training": {"fa": "آموزش", "en": "Training"},
        "mode_challenge": {"fa": "چالش", "en": "Challenge"},
        "toast_classic_note": {"fa": "بازی کلاسیک: برگشت حرکت غیرفعال است", "en": "Classic game: undo is disabled"},

        # ------------------------------------------------------------- game
        "mode_ai": {"fa": "مبارزه با رایانه", "en": "Versus Computer"},
        "mode_local": {"fa": "دو نفره", "en": "Two Players"},
        "turn_of_fmt": {"fa": "نوبت: %s", "en": "Turn: %s"},
        "walls_left_fmt": {"fa": "دیوار: %s", "en": "Walls: %s"},
        "walls_left_of_fmt": {"fa": "دیوار: %s از %s", "en": "Walls: %s of %s"},
        "game_over_label": {"fa": "پایان بازی", "en": "Game Over"},
        "btn_pause": {"fa": "توقف", "en": "Pause"},
        "btn_resume": {"fa": "ادامه", "en": "Resume"},
        "btn_restart": {"fa": "شروع دوباره", "en": "Restart"},
        "btn_undo": {"fa": "برگشت", "en": "Undo"},
        "btn_main_menu": {"fa": "منوی اصلی", "en": "Main Menu"},
        "btn_move_mode": {"fa": "حرکت", "en": "Move"},
        "btn_wall_mode": {"fa": "دیوار", "en": "Wall"},
        "btn_wall_v": {"fa": "چوب عمودی", "en": "Vertical Wall"},
        "btn_wall_h": {"fa": "چوب افقی", "en": "Horizontal Wall"},
        "btn_orientation": {"fa": "جهت", "en": "Direction"},
        "orientation_h": {"fa": "افقی", "en": "Horizontal"},
        "orientation_v": {"fa": "عمودی", "en": "Vertical"},
        "btn_guide": {"fa": "راهنمای حرکت", "en": "Move Guide"},
        "pause_title": {"fa": "توقف بازی", "en": "Paused"},
        "restart_confirm_title": {"fa": "شروع دوباره؟", "en": "Restart?"},
        "restart_confirm_text": {"fa": "اوضاع فعلی بازی از بین می‌رود.", "en": "Current position will be lost."},
        "exit_confirm_title": {"fa": "خروج از بازی؟", "en": "Leave game?"},
        "exit_confirm_text": {"fa": "این بازی تمام‌نشده حساب می‌شود.", "en": "This game will be counted as unfinished."},

        # -------------------------------------------------------- end screen
        "end_winner_fmt": {"fa": "%s برنده شد!", "en": "%s wins!"},
        "end_you_win": {"fa": "شما بردید!", "en": "You win!"},
        "end_you_lose": {"fa": "شما باختید!", "en": "You lose!"},
        "end_moves": {"fa": "حرکت‌ها", "en": "Moves"},
        "end_walls_used": {"fa": "دیوارهای استفاده‌شده", "en": "Walls used"},
        "end_duration": {"fa": "زمان بازی", "en": "Duration"},
        "btn_play_again": {"fa": "بازی مجدد", "en": "Play Again"},
        "new_record": {"fa": "رکورد جدید!", "en": "New record!"},
        "level_up_fmt": {"fa": "سطح جدید: %s", "en": "New level: %s"},
        "points_earned_fmt": {"fa": "+%s امتیاز", "en": "+%s points"},

        # ---------------------------------------------------------- settings
        "settings_title": {"fa": "تنظیمات", "en": "Settings"},
        "settings_language": {"fa": "زبان", "en": "Language"},
        "settings_sound": {"fa": "صدا", "en": "Sound"},
        "settings_difficulty": {"fa": "درجه سختی رایانه", "en": "AI Difficulty"},
        "difficulty_easy": {"fa": "آسان", "en": "Easy"},
        "difficulty_medium": {"fa": "متوسط", "en": "Medium"},
        "difficulty_hard": {"fa": "سخت", "en": "Hard"},
        "diff_easy_sub": {"fa": "حرکت‌های ساده با اشتباهات کنترل‌شده", "en": "Simple moves, controlled mistakes"},
        "diff_medium_sub": {"fa": "مسیر دو طرف را می‌سنجد و منطقی دیوار می‌گذارد", "en": "Checks both paths, uses walls logically"},
        "diff_hard_sub": {"fa": "جست‌وجوی چند حرکت آینده با Minimax", "en": "Multi-move search with Minimax"},
        "settings_undo": {"fa": "امکان برگشت حرکت", "en": "Allow Undo"},
        "settings_guide": {"fa": "راهنمای حرکت", "en": "Move Guide"},
        "settings_reset": {"fa": "بازنشانی پیشرفت", "en": "Reset Progress"},
        "reset_confirm_title": {"fa": "بازنشانی پیشرفت؟", "en": "Reset progress?"},
        "reset_confirm_text": {"fa": "همه امتیازها و رکوردها پاک می‌شوند.", "en": "All points and records will be erased."},

        # ------------------------------------------------------------- stats
        "stats_title": {"fa": "آمار بازی", "en": "Statistics"},
        "stats_games": {"fa": "بازی‌ها", "en": "Games"},
        "stats_wins": {"fa": "بردها", "en": "Wins"},
        "stats_losses": {"fa": "باخت‌ها", "en": "Losses"},
        "stats_win_rate": {"fa": "نرخ برد", "en": "Win rate"},
        "stats_points": {"fa": "امتیاز", "en": "Points"},
        "stats_level": {"fa": "سطح بازیکن", "en": "Player level"},
        "stats_streak": {"fa": "برد متوالی", "en": "Current streak"},
        "stats_best_streak": {"fa": "بهترین رکورد", "en": "Best streak"},
        "stats_best_win": {"fa": "سریع‌ترین برد", "en": "Fastest win"},
        "stats_moves_unit": {"fa": "حرکت", "en": "moves"},
        "stats_no_win_yet": {"fa": "—", "en": "—"},

        # ---------------------------------------------------------- how-to
        "howto_title": {"fa": "راهنمای بازی", "en": "How to Play"},
        "howto_goal": {"fa": "هدف بازی", "en": "Goal"},
        "howto_goal_text": {
                "fa": "هر بازیکن باید مهره‌ی خود را از طرف صفحه به ردیف مقابل برساند. قرمز باید به ردیف بالای صفحه و آبی به ردیف پایین برسد. اولین مهره‌ای که به مقصد برسد برنده است.",
                "en": "Each player must move their pawn from their side to the opposite row. Red must reach the top row, blue the bottom row. The first pawn to arrive wins."
        },
        "howto_moves": {"fa": "حرکت مهره", "en": "Moving the pawn"},
        "howto_moves_text": {
                "fa": "در هر نوبت می‌توانید مهره را یک خانه در چهار جهت حرکت دهید، به‌شرطی که دیواری راه را نبندد. اگر مهره حریف چسبیده باشد و پشتش آزاد باشد، می‌توانید از روی آن بپرید.",
                "en": "Each turn move your pawn one cell in any of the four directions, as long as no wall blocks the way. If the opponent's pawn is adjacent and the cell behind it is open, you may jump over it."
        },
        "howto_jumps": {"fa": "پرش از روی مهره", "en": "Jumping"},
        "howto_jumps_text": {
                "fa": "اگر پشت مهره‌ی حریف با دیوار یا لبه‌ی صفحه بسته شده باشد، می‌توانید به‌صورت مورب به کنارش بپرید. این تنها حرکت مورب مجاز در بازی است.",
                "en": "If the cell behind the opponent's pawn is blocked by a wall or the board edge, you may sidestep diagonally. This is the only allowed diagonal move."
        },
        "howto_walls": {"fa": "قرار دادن دیوار", "en": "Placing walls"},
        "howto_walls_text": {
                "fa": "به‌جای حرکت می‌توانید یک دیوار بگذارید. دیوار باید بین دو خانه باشد، با دیوارهای دیگر تداخل نکند و هرگز مسیر رسیدن هیچ بازیکنی به مقصدش را به‌طور کامل نبندد. هر بازیکن ۱۰ دیوار دارد.",
                "en": "Instead of moving you may place one wall. A wall must sit between two cells, must not overlap other walls, and must never fully block any player's route to the goal. Each player owns 10 walls."
        },
        "howto_touch": {"fa": "کنترل لمسی", "en": "Touch controls"},
        "howto_touch_text": {
                "fa": "مهره‌تان را لمس کنید تا خانه‌های مجاز سبز شوند، بعد خانه‌ی مقصد را بزنید. در حالت دیوار، اول لمس پیش‌نمایش را نشان می‌دهد و لمس دوم همان دیوار را می‌گذارد. دیوار نامعتبر با رنگ قرمز هشدار می‌دهد.",
                "en": "Tap your pawn to light up the legal cells in green, then tap the destination. In wall mode the first tap shows a preview and the second tap places that wall. An invalid wall turns red as a warning."
        },
        "howto_next": {"fa": "بعدی", "en": "Next"},
        "howto_prev": {"fa": "قبلی", "en": "Previous"},
        "howto_page_fmt": {"fa": "%s از %s", "en": "%s of %s"},

        # ----------------------------------------------------------- toasts
        "toast_pawn_selected": {"fa": "مهره انتخاب شد — خانه‌ی سبز را لمس کنید", "en": "Pawn selected — tap a green cell"},
        "toast_wall_mode": {"fa": "حالت دیوار: لمس اول پیش‌نمایش، لمس دوم قرارگیری", "en": "Wall mode: first tap previews, second tap places"},
        "toast_move_mode": {"fa": "حالت حرکت: مهره‌ی خود را لمس کنید", "en": "Move mode: tap your pawn"},
        "toast_wall_placed": {"fa": "دیوار قرار گرفت", "en": "Wall placed"},
        "toast_undo": {"fa": "حرکت برگشت داده شد", "en": "Move undone"},
        "toast_undo_unavailable": {"fa": "برگشت در این وضعیت ممکن نیست", "en": "Undo is not available now"},
        "toast_not_your_turn": {"fa": "نوبت حریف است", "en": "Not your turn"},
        "toast_ai_thinking": {"fa": "رایانه فکر می‌کند…", "en": "Computer is thinking…"},
        "toast_settings_saved": {"fa": "تنظیمات ذخیره شد", "en": "Settings saved"},
        "toast_progress_reset": {"fa": "پیشرفت بازنشانی شد", "en": "Progress reset"},

        # ---------------------------------------------------- training (stage 3)
        "train_pick_title": {"fa": "یک درس را انتخاب کن", "en": "Choose a lesson"},
        "train_pick_note": {"fa": "هر درس یک مهارت از قوانین بازی را تمرین می‌کند.", "en": "Each lesson drills one rule of the game."},
        "train_done_badge": {"fa": "کامل شد", "en": "Done"},
        "train_remaining": {"fa": "مانده", "en": "Remaining"},
        "train_complete": {"fa": "آفرین! این درس کامل شد.", "en": "Well done! Lesson complete."},
        "train_next": {"fa": "درس بعدی", "en": "Next Lesson"},
        "train_finish": {"fa": "پایان آموزش", "en": "Finish Training"},
        "train_all_done": {"fa": "همه درس‌ها کامل شد! حالا آماده میدان واقعی هستی.", "en": "All lessons complete! You are ready for real matches."},
        "train_locked_move": {"fa": "در این درس فقط حرکت مهره مجاز است.", "en": "Only pawn moves are allowed in this lesson."},
        "train_locked_wall": {"fa": "در این درس فقط قرار دادن دیوار مجاز است.", "en": "Only wall placement is allowed in this lesson."},
        "train_steps_left": {"fa": "قدم باقی‌مانده", "en": "steps left"},
        "train_move_title": {"fa": "حرکت مهره", "en": "Moving the pawn"},
        "train_move_text": {
                "fa": "مهره قرمز را لمس کن تا خانه‌های مجاز سبز شوند، بعد خانه مقصد را بزن. سه خانه به سمت ردیف بالای سبز برو تا درس تمام شود.",
                "en": "Tap the red pawn to light up the legal cells, then tap a destination. Walk three cells toward the green top row to finish."
        },
        "train_move_hint": {"fa": "هر بار یک خانه به سمت بالا", "en": "One cell up at a time"},
        "train_wall_title": {"fa": "قرار دادن دیوار", "en": "Placing a wall"},
        "train_wall_text": {
                "fa": "دکمه دیوار را بزن و با یک یا دو دیوار مسیر مهره آبی را حداقل ۲ خانه طولانی‌تر کن. لمس اول پیش‌نمایش را نشان می‌دهد و لمس دوم دیوار را می‌گذارد.",
                "en": "Switch to wall mode and use one or two walls to make the blue pawn's path at least 2 cells longer. First tap previews, second tap places."
        },
        "train_wall_hint": {"fa": "مسیر آبی را حداقل ۲ خانه طولانی کن", "en": "Make the blue path at least 2 cells longer"},
        "train_jump_title": {"fa": "پرش از روی حریف", "en": "Jumping over the opponent"},
        "train_jump_text": {
                "fa": "مهره آبی دقیقاً جلوی توست. مثل یک حرکت عادی می‌توانی مستقیم از رویش بپری؛ خانه سبز پشت سرش را لمس کن.",
                "en": "The blue pawn stands right in front of you. You may jump straight over it like a normal move — tap the green cell behind it."
        },
        "train_jump_hint": {"fa": "پرش مستقیم به خانه پشت مهره آبی", "en": "Straight jump behind the blue pawn"},
        "train_block_title": {"fa": "مسدود کردن مسیر", "en": "Blocking the path"},
        "train_block_text": {
                "fa": "با چند دیوار مسیر آبی را حداقل ۴ خانه طولانی‌تر کن. دقت کن: هیچ دیواری نمی‌تواند مسیر را کامل ببندد؛ بازی چنین دیواری را رد می‌کند.",
                "en": "Use several walls to stretch the blue path by at least 4 cells. Careful: no wall may fully block a path — the game rejects it."
        },
        "train_block_hint": {"fa": "مسیر آبی را حداقل ۴ خانه طولانی کن", "en": "Make the blue path at least 4 cells longer"},
        "train_win_title": {"fa": "شرایط پیروزی", "en": "Winning the game"},
        "train_win_text": {
                "fa": "فقط یک خانه تا پیروزی فاصله داری! به ردیف بالای صفحه برو و بازی را ببر.",
                "en": "You are one cell away from victory! Reach the top row and win the game."
        },
        "train_win_hint": {"fa": "به خانه سبز در ردیف بالا برو", "en": "Move to the green cell on the top row"},

        # --------------------------------------------------- challenges (stage 3)
        "challenge_pick_title": {"fa": "یک چالش انتخاب کن", "en": "Pick a challenge"},
        "challenge_pick_note": {"fa": "سناریوهای آماده با موقعیت‌های خاص؛ پیروزی در چالش امتیاز اضافه دارد.", "en": "Pre-designed positions; winning a challenge earns bonus points."},
        "challenge_done_badge": {"fa": "انجام شد", "en": "Cleared"},
        "challenge_win_title": {"fa": "چالش کامل شد!", "en": "Challenge complete!"},
        "challenge_lose_title": {"fa": "چالش ناتمام ماند", "en": "Challenge failed"},

        # ------------------------------------------------------- stats (stage 3)
        "stats_walls_used_total": {"fa": "دیوارهای استفاده‌شده", "en": "Walls used"},
        "stats_by_difficulty": {"fa": "بازی‌ها به تفکیک سختی", "en": "Games by difficulty"},
        "stats_games_fmt": {"fa": "%s بازی • %s برد", "en": "%s games • %s wins"},
        "stats_challenges_done": {"fa": "چالش‌های کامل‌شده", "en": "Challenges cleared"},
        "stats_training_done": {"fa": "درس‌های آموزش", "en": "Lessons completed"},

        # ----------------------------------------------------- error mapping
        "err_WALL_BLOCKED": {"fa": "حرکت با دیوار مسدود شده است.", "en": "A wall blocks that move."},
        "err_CELL_OCCUPIED": {"fa": "آن خانه اشغال شده است.", "en": "That cell is occupied."},
        "err_DIAGONAL_NOT_ALLOWED": {"fa": "حرکت مورب مجاز نیست.", "en": "Diagonal moves are not allowed."},
        "err_INVALID_DEST": {"fa": "مقصد نامعتبر است.", "en": "Invalid destination."},
        "err_WALL_OVERLAP": {"fa": "دیوار با دیوار موجود تداخل دارد.", "en": "The wall overlaps an existing wall."},
        "err_WALL_BLOCKS_ALL_PATHS": {"fa": "این دیوار مسیر یک بازیکن را کامل می‌بندد.", "en": "This wall would fully block a player's path."},
        "err_NO_WALLS_LEFT": {"fa": "دیوارهای این بازیکن تمام شده است.", "en": "This player has no walls left."},
        "err_OUT_OF_BOARD": {"fa": "خارج از محدوده صفحه است.", "en": "Outside the board."},
        "err_INVALID_ORIENTATION": {"fa": "جهت دیوار نامعتبر است.", "en": "Invalid wall orientation."},
        "err_NOT_YOUR_TURN": {"fa": "نوبت این بازیکن نیست.", "en": "It is not this player's turn."},
        "err_GAME_OVER": {"fa": "بازی تمام شده است.", "en": "The game is over."},
        "err_INVALID_ACTION": {"fa": "اکشن نامعتبر است.", "en": "Invalid action."},
        "err_HAMMER_DISABLED": {"fa": "چکش در این مسابقه فعال نیست.", "en": "The hammer is disabled in this match."},
        "err_NO_HAMMER": {"fa": "چکش این بازیکن قبلاً مصرف شده است.", "en": "This player's hammer is already spent."},
        "err_NO_WALL_TARGET": {"fa": "اینجا قطعه‌ای برای تخریب وجود ندارد.", "en": "Nothing to break here."},
        "err_WALL_SYSTEM": {"fa": "دیوار سیاه سیستم قابل تخریب نیست.", "en": "System walls cannot be broken."},
        "err_INVALID_SEED": {"fa": "عدد Seed باید بین ۱ تا ۵۰۰۰ باشد یا خالی.", "en": "Seed must be 1..5000 or empty."},

        # ------------------------------------------------- v0.5.0 — hammer
        "btn_hammer": {"fa": "چکش", "en": "Hammer"},
        "toast_hammer_mode": {"fa": "حالت چکش: دیوار حریف را لمس کن تا یک خانه‌اش شکسته شود (لمس دیوار سیاه یا خانه خالی کار نمی‌کند)", "en": "Hammer mode: tap an enemy wall to break one of its segments (system walls and empty spots do nothing)"},
        "toast_hammer_used": {"fa": "چکش خورد! یک قطعه دیوار شکست و نوبت به حریف رفت", "en": "Smash! One wall segment broke and the turn passed"},
        "toast_hammer_cancel": {"fa": "چکش لغو شد — چیزی مصرف نشد", "en": "Hammer cancelled — nothing was spent"},
        "hammer_spent": {"fa": "چکش مصرف شده", "en": "Hammer spent"},
        "hammer_rebuild_note": {"fa": "محل شکسته را می‌توان با دیوارگذاری عادی دوباره بست", "en": "A broken gap can be sealed again with a normal wall placement"},
        "system_wall": {"fa": "دیوار سیاه سیستم", "en": "System wall"},

        # --------------------------------------------- v0.5.0 — game modes
        "menu_game_modes": {"fa": "حالت‌های بازی", "en": "Game Modes"},
        "menu_game_modes_sub": {"fa": "سه حالت زمین + قابلیت‌های تیک‌خور", "en": "Three board modes + feature ticks"},
        "modes_title": {"fa": "انتخاب حالت بازی", "en": "Choose a Game Mode"},
        "modes_start": {"fa": "شروع بازی", "en": "Start Game"},
        # v0.6.0 — single Play entry + on-page opponent/difficulty
        "menu_play": {"fa": "بازی", "en": "Play"},
        "menu_play_sub": {"fa": "حالت، حریف و درجه سختی را در صفحه بعدی انتخاب کنید", "en": "Pick the mode, opponent and difficulty on the next page"},
        "opponent_title": {"fa": "حریف", "en": "Opponent"},
        "difficulty_title": {"fa": "درجه سختی", "en": "Difficulty"},
        "difficulty_normal": {"fa": "نرمال", "en": "Normal"},
        "card_selected": {"fa": "انتخاب شد", "en": "Selected"},
        "gmode_preplaced": {"fa": "دیوارهای از پیش چیده‌شده", "en": "Preplaced Walls"},
        "gmode_preplaced_desc": {"fa": "از ابتدا دیوارهای سیاه سیستم روی صفحه‌اند؛ شکستن‌شان ممکن نیست", "en": "Black system walls start on the board; they can never be hammered"},
        "gmode_preplaced_diff": {"fa": "مسابقه با موانع آماده شروع می‌شود", "en": "Match starts with ready-made obstacles"},
        "gmode_breaker": {"fa": "دیوارشکن", "en": "Wall Breaker"},
        "gmode_breaker_desc": {"fa": "هر بازیکن یک چکش دارد: یک قطعه دیوار حریف را بشکن یا شکاف را بازسازی کن", "en": "Each player gets one hammer: break an opponent wall segment or rebuild a gap"},
        "gmode_breaker_diff": {"fa": "چکش به بازی اضافه می‌شود", "en": "Adds the hammer to the game"},
        "gmode_classic": {"fa": "کلاسیک", "en": "Classic"},
        "gmode_classic_desc": {"fa": "قوانین استاندارد کوئوری‌دور: شروع از وسط، رسیدن به ردیف مقابل", "en": "Standard Quoridor: center start, reach the opposite row"},
        "gmode_classic_diff": {"fa": "همان قوانین پایه", "en": "The base rules"},
        "gmode_corner": {"fa": "حالت گوشه", "en": "Corner Mode"},
        "gmode_corner_desc": {"fa": "قرمز از گوشه پایین-چپ شروع می‌کند و باید به گوشه بالا-راست برسد؛ آبی برعکس", "en": "Red starts bottom-left and must reach the top-right corner; blue the reverse"},
        "gmode_corner_diff": {"fa": "مسیر مورب طولانی‌تر و دیوارگذاری حول دو گوشه", "en": "A longer diagonal race with wall fights around the two corners"},
        "gmode_corner_win": {"fa": "برد = رسیدن به خانه گوشه مقابل", "en": "Win = reach the opposite corner cell"},
        "gmode_center": {"fa": "حالت مرکزی", "en": "Center Mode"},
        "gmode_center_desc": {"fa": "هر دو از لبه‌های چپ و راست شروع می‌کنند؛ اولین مهره‌ای که به خانه مرکزی صفحه برسد برنده است", "en": "Both start on the left / right edges; the first pawn to reach the center cell wins"},
        "gmode_center_diff": {"fa": "مسابقه سرعت به مرکز، با نبرد دیوار در قلب صفحه", "en": "A sprint to the middle with wall fights at the heart of the board"},
        "gmode_center_win": {"fa": "برد = اولین رسیدن به خانه مرکزی", "en": "Win = first to reach the center cell"},
        "opt_preplaced": {"fa": "دیوارهای پیش‌چیده (سیاه)", "en": "Preplaced Walls (black)"},
        "opt_preplaced_sub": {"fa": "چند دیوار سیاه سیستم قبل از شروع روی صفحه می‌نشیند", "en": "A few black system walls are set before the match"},
        "opt_seed": {"fa": "عدد Seed (اختیاری)", "en": "Seed Number (optional)"},
        "opt_seed_sub": {"fa": "خالی = تصادفی؛ عدد ۱ تا ۵۰۰۰ = چیدمان تکرارشدنی", "en": "Empty = random; 1..5000 = reproducible layout"},
        "opt_seed_hint": {"fa": "مثلاً ۴۲۰", "en": "e.g. 420"},
        "opt_wall_breaker": {"fa": "Wall Breaker (فعال‌سازی چکش)", "en": "Wall Breaker (enable hammer)"},
        "opt_wall_breaker_sub": {"fa": "هر بازیکن یک چکش دارد؛ با آن یک خانه از دیوار حریف را می‌شکند", "en": "Each player gets one hammer; break one segment of a wall with it"},
        "seed_label_fmt": {"fa": "Seed: %s", "en": "Seed: %s"},

        # v0.6.1 — independent feature ticks combinable with every board mode
        "modes_board_title": {"fa": "حالت زمین (یکی از سه حالت)", "en": "Board Mode (pick one of three)"},
        "modes_features_title": {"fa": "قابلیت‌های اختیاری (تیک خاموش/روشن)", "en": "Optional Features (on/off ticks)"},
        "modes_toggle_combines": {"fa": "در هر سه حالت زمین قابل اجراست", "en": "Runs with any of the three board modes"},
        "toggle_on": {"fa": "روشن", "en": "ON"},
        "toggle_off": {"fa": "خاموش", "en": "OFF"},

        # ------------------------------------------ v0.5.0 — customization
        "menu_customize": {"fa": "شخصی‌سازی", "en": "Customization"},
        "menu_customize_sub": {"fa": "شخصیت، لباس و طرح دیوار", "en": "Characters, outfits & wall skins"},
        "customize_title": {"fa": "شخصی‌سازی", "en": "Customization"},
        "customize_player_red": {"fa": "بازیکن قرمز", "en": "Red Player"},
        "customize_player_blue": {"fa": "بازیکن آبی", "en": "Blue Player"},
        "customize_characters": {"fa": "شخصیت", "en": "Character"},
        "customize_outfits": {"fa": "لباس", "en": "Outfit"},
        "customize_wall_skins": {"fa": "طرح دیوار (WALL SKINS)", "en": "Wall Skins"},
        "char_knight": {"fa": "شوالیه", "en": "Knight"},
        "char_warrior": {"fa": "جنگجو", "en": "Warrior"},
        "char_soldier": {"fa": "سرباز", "en": "Soldier"},
        "char_robot": {"fa": "ربات", "en": "Robot"},
        "char_ninja": {"fa": "نینجا", "en": "Ninja"},
        "char_mage": {"fa": "جادوگر", "en": "Mage"},
        "outfit_classic": {"fa": "لباس کلاسیک", "en": "Classic"},
        "outfit_armor": {"fa": "زره", "en": "Armor"},
        "outfit_war": {"fa": "لباس جنگی", "en": "War Dress"},
        "outfit_fantasy": {"fa": "لباس فانتزی", "en": "Fantasy"},
        "skin_wood": {"fa": "چوب طبیعی", "en": "Natural Wood"},
        "skin_dark_wood": {"fa": "چوب تیره", "en": "Dark Wood"},
        "skin_gold": {"fa": "چوب طلایی", "en": "Golden Wood"},
        "skin_stone": {"fa": "سنگی", "en": "Stone"},
        "skin_metal": {"fa": "فلزی", "en": "Metal"},
        "skin_fantasy": {"fa": "فانتزی", "en": "Fantasy"},
        "item_locked": {"fa": "قفل", "en": "Locked"},
        "customize_note": {"fa": "این انتخاب‌ها فقط ظاهر بازی را تغییر می‌دهند و هیچ اثری در قوانین ندارند.", "en": "These choices only change looks and never affect the rules."},
        "customize_saved": {"fa": "شخصی‌سازی ذخیره شد", "en": "Customization saved"},

        # -------------------------------------------------- v0.5.0 — howto
        "howto_hammer": {"fa": "چکش (Wall Breaker)", "en": "Hammer (Wall Breaker)"},
        "howto_hammer_text": {
                "fa": "در مسابقه‌هایی که Wall Breaker روشن است، هر بازیکن یک چکش دارد. چکش جای یک حرکت عادی را می‌گیرد: آن را انتخاب کن و روی دیوار حریف بزن تا فقط «یک خانه» از آن شکسته شود. دیوارهای سیاه سیستم هرگز نمی‌شکنند. محل شکسته به‌صورت شکاف باز می‌شود و هر دو بازیکن می‌توانند بعداً با یک دیوارگذاری عادی آن را دوباره ببندند (یک دیوار کم می‌شود). اگر منصرف شوی و حالت دیگری را انتخاب کنی، چکش مصرف نمی‌شود.",
                "en": "In matches with Wall Breaker on, each player owns one hammer. The hammer replaces a normal move: select it and tap an enemy wall to break exactly one of its segments. Black system walls can never break. The broken spot becomes a passable gap that either player may later seal with a normal wall placement (costs one wall). If you change your mind and pick another mode, nothing is spent."
        },
        "howto_modes": {"fa": "حالت‌های بازی", "en": "Game Modes"},
        "howto_modes_text": {
                "fa": "سه حالت زمین داریم: «کلاسیک» (شروع از وسط و رسیدن به ردیف مقابل)، «حالت گوشه» (شروع از گوشه‌های پایین-چپ و بالا-راست و برد با رسیدن به گوشه مقابل) و «حالت مرکزی» (شروع از لبه چپ و راست و برد با اولین رسیدن به خانه مرکزی). ابتدا یکی از این سه حالت را انتخاب می‌کنید. سپس دو قابلیت اختیاری به‌شکل تیک خاموش/روشن در اختیار دارید که با هر کدام از سه حالت ترکیب می‌شوند: تیک «دیوارهای پیش‌چیده سیاه» و تیک «دیوارشکن» برای فعال شدن چکش. مثلاً اگر تیک دیوارشکن روشن باشد و حالت گوشه یا مرکزی را انتخاب کنید، مسابقه در همان حالت با چکش اجرا می‌شود. با روشن کردن تیک دیوارهای پیش‌چیده می‌توانید Seed عددی (۱..۵۰۰۰) برای چیدمان تکرارشدنی بدهید. دیوارهای سیاه سیستم قابل شکستن نیستند و جزو ۱۰ دیوار بازیکنان حساب نمی‌شوند.",
                "en": "There are three board modes: Classic (center start, reach the opposite row), Corner Mode (start at the bottom-left / top-right corners; win by reaching the opposite corner) and Center Mode (start on the left / right edges; win by being first to reach the center cell). First pick ONE of the three. Then two optional features are available as on/off ticks that combine with any of the three: the black Preplaced Walls tick and the Wall Breaker tick that unlocks the hammer. For example, with the Wall Breaker tick on and Corner or Center selected, the match runs inside that mode WITH the hammer. Turning the Preplaced tick on also reveals the numeric Seed field (1..5000) for a reproducible layout. Black system walls can never be broken and never count against any player's 10 walls."
        },
        "howto_customize": {"fa": "شخصی‌سازی", "en": "Customization"},
        "howto_customize_text": {
                "fa": "از منوی «شخصی‌سازی» می‌توانید شخصیت (شوالیه، جنگجو، سرباز، ربات، نینجا، جادوگر)، لباس و طرح دیوار هر بازیکن را جداگانه انتخاب کنید. انتخاب‌ها ذخیره می‌شوند و فقط ظاهر را تغییر می‌دهند؛ هیچ تغییری در قوانین یا مزیت بازی ایجاد نمی‌کنند.",
                "en": "In the Customization menu you can pick each player's character (Knight, Warrior, Soldier, Robot, Ninja, Mage), outfit and wall skin separately. Choices are saved and change only the look — they never touch the rules or grant any advantage."
        },
}


func _ready() -> void:
        var saved := "fa"
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("get_setting"):
                saved = str(sm.get_setting("locale", DEFAULT_LOCALE))
        _apply(saved, false)


# ------------------------------------------------------------------- API

func tr_key(key: String) -> String:
        var entry: Variant = STRINGS.get(key)
        if entry is Dictionary:
                var table: Dictionary = entry
                if table.has(locale):
                        return str(table[locale])
                if table.has(DEFAULT_LOCALE):
                        return str(table[DEFAULT_LOCALE])
        return key


## Godot's built-in tr() calls this when using the autoload name; we also
## expose tr_key explicitly. Overriding Object.tr() is not possible, so UI
## code calls L.tr_key() (aliased below as t()).
func t(key: String) -> String:
        return tr_key(key)


func err(code: String) -> String:
        return tr_key("err_%s" % code)


func is_rtl() -> bool:
        return locale == "fa"


func set_locale(value: String) -> void:
        if value == locale:
                return
        _apply(value, true)


func num(value: int) -> String:
        return numify(str(value))


## Convert western digits inside an already-formatted string when in fa locale.
func numify(s: String) -> String:
        if not is_rtl():
                return s
        var west := "0123456789"
        var persian := "۰۱۲۳۴۵۶۷۸۹"
        for i in west.length():
                s = s.replace(west[i], persian[i])
        return s


func numf(value: float, decimals := 0) -> String:
        var s := String.num(value, decimals)
        if is_rtl():
                var west := "0123456789"
                var persian := "۰۱۲۳۴۵۶۷۸۹"
                for i in west.length():
                        s = s.replace(west[i], persian[i])
        return s


func time_str(seconds: int) -> String:
        @warning_ignore("integer_division")
        var m := seconds / 60
        var s := seconds % 60
        return "%s:%s" % [num(m), "%02d" % s if not is_rtl() else _pad2(s)]


func _pad2(value: int) -> String:
        var s := num(value)
        return s if value >= 10 else "۰" + s


# ------------------------------------------------------------- internals

func _apply(value: String, emit := true) -> void:
        locale = value if STRINGS.values().any(
                func(e: Dictionary) -> bool: return e.has(value)
        ) else DEFAULT_LOCALE
        if emit:
                var sm := get_node_or_null("/root/SaveManager")
                if sm != null and sm.has_method("set_setting"):
                        sm.set_setting("locale", locale)
                locale_changed.emit(locale)
