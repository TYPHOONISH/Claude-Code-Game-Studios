# Original models for every boss

Asked by the user on 2026-12-24, important: a boss must never be an ordinary enemy drawn bigger. Every boss gets a
body of its own that is met nowhere among the ordinary enemies. To be drawn as soon as the picture limit resets
(2026-12-25, about 10:21 UTC).

## Order of work
1. Bosses, in the order of the table (the player meets the early ones first): one look picture, then walk and act sheets
   in the chibi style of the game, imported like the other monsters (tools/import_foes.py), a kind of its own in
   assets/data/tuning.json and cast_enemies.json, marked as a boss, never listed in the crowd of any stage.
2. A test that fails when a boss of the campaign or of another mode uses a kind that also walks in a crowd, or when two
   bosses share a body.
3. Everything of 2026-12-24 that was made in code for want of the generator, drawn anew:
   - boss moves (src/boss_moves.gd): falling rocks, teeth of the ground wave, shield, stars over the head
   - title screen: background without the logo and with more depth, fire of the button, flames of the logo
   - metro car: the rest of the pictures (scratch job list m/car2.txt), gangway, seats
   - the cloth under the heroes' belts (painted over by script), the patches under painted swords
4. The daily limit may not suffice for all: go on each day after the reset; keep the status column true.

## Bosses
| Stage | Id | Name | Body today | Place | Brief | Status |
|---|---|---|---|---|---|---|
| 8 | metro_08 | КОНТРОЛЁР | sieve | carriage | Он проверяет билеты с самой первой ночи. | to draw |
| 18 | metro_18 | ДЕЖУРНАЯ | granny | platform | Тридцать лет она просила не стоять у края. | to draw |
| 20 | metro_20 | МАШИНИСТ | boss | tracks | На путях стоит кто-то большой. Поезд ему по пояс. | to draw |
| 26 | cemetery_06 | СТАРЫЙ ПРОХОР | hooded | angels | Могильщик, который сам себя закопал. И передумал. | to draw |
| 37 | cemetery_17 | БЕЛАЯ ДАМА | bride | catacombs | Её боятся даже остальные. | to draw |
| 40 | cemetery_20 | ХОЗЯИН ПОГОСТА | boss | angels | Он поднял их всех. Мефодий узнал лопату. | to draw |
| 47 | city_07 | УЧАСТКОВЫЙ | guard | cinema | Он всё ещё ведёт приём граждан. | to draw |
| 58 | city_18 | ДЯДЯ ВАСЯ | krasnukh | street | Свежее мясо. Он про тебя. | to draw |
| 60 | city_20 | МЭР | boss | cinema | Он обещал остаться с народом. Сдержал слово. | to draw |
| 66 | lab_06 | ЛАБОРАНТ СЕМЁН | spitter | pumps | Он пробовал все пробирки. По алфавиту. | to draw |
| 74 | lab_14 | НАЧАЛЬНИК ОХРАНЫ | guard | lab | Щит выдержал всё. Кроме первой ночи. | to draw |
| 79 | lab_19 | ДОКТОР РОТ | hooded | lab | Тот самый, чья фамилия на вывеске. | to draw |
| 80 | lab_heart | ПРАРОДИТЕЛЬ | boss | reactor | Последняя дверь. За ней тот, с кого всё началось. | keeps his own body |
| 86 | drain_06 | ВОДЯНОЙ | diver | raft | Сорок лет чистил трубы. Теперь трубы чистят им. | to draw |
| 95 | drain_15 | НЯНЯ | screamer | pumps | Она качает коконы и поёт. Песня знакомая. | to draw |
| 100 | drain_20 | ПЕРВЕНЕЦ | boss | pumps | Самый большой кокон открылся последним. | to draw |
| 105 | base_05 | ПРАПОРЩИК | soldier | bunker | Склад он не отдаст. Даже сейчас. | to draw |
| 114 | base_14 | ГЕНЕРАЛ | hooded | yard | Он всё ещё командует. И его слушаются. | to draw |
| 120 | roof_third | ТРЕТЬЯ | third | roof | Выше только луна. И она. | keeps his own body |
| 125 | metro2_05 | КОНДУКТОР МОРОЗ | sieve | snowtrain | Следующая остановка: минус сорок. | to draw |
| 133 | metro2_13 | СНЕГУРОЧКА | bride | fair | Ёлку ей не нарядили. Она обиделась. | to draw |
| 139 | metro2_19 | БРАТЬЯ | guard | icestation | Один смотрит вперёд. Второй тоже. | to draw |
| 140 | metro2_20 | ЛЕДЯНОЙ МАШИНИСТ | boss | snowtrain | Осколок вмёрз ему в грудь. Первый из шести. | to draw |
| 146 | cemetery2_06 | ПЛАКАЛЬЩИЦА | screamer | frozenlake | Плачет так, что бегут даже мёртвые. К тебе. | to draw |
| 154 | cemetery2_14 | ЧЁРНЫЙ КОПАТЕЛЬ | hooded | snowforest | Он искал золото. Нашёл компанию. | to draw |
| 160 | cemetery2_20 | АННА | bride | snowforest | Она помнит только, что её кто-то ждал. | to draw |
| 164 | drain2_04 | БОЦМАН | diver | shiphold | Корабль вмёрз в лёд. Боцман вахту не сдал. | to draw |
| 173 | drain2_13 | СТАРШИЙ СЫН | krasnukh | icefall | Он не хочет спать. Он хочет к маме. | to draw |
| 179 | drain2_19 | СТАРШАЯ ПРЯХА | granny | icestation | Одна вяжет. Другая вяжет тебя. | to draw |
| 180 | drain2_20 | ПОДЛЁДНЫЙ | boss | icefall | Он спал на осколке, как дракон на золоте. | to draw |
| 185 | city2_05 | ДЕД ХОЛОД | krasnukh | fair | Мешок у него большой. И он шевелится. | to draw |
| 193 | city2_13 | КОРОЛЬ КАТКА | hooded | icerink | Корона подмёрзла, характер тоже. | to draw |
| 200 | city2_20 | МЕТЕЛЬ | boss | icerink | Эта метель ходит на двух ногах. | to draw |
| 205 | base2_05 | СНАЙПЕР | soldier | cablecar | Сидит в кабинке канатки. Ни разу не промахнулся. До тебя. | to draw |
| 212 | base2_12 | КАПИТАН РОЩИН | guard | outpost | Командир Грома. Отдал последний приказ и сам его выполняет. | to draw |
| 220 | base2_20 | КОМБАТ | boss | tower | Приказ был: не пропустить никого. Он не пропускает. | to draw |
| 225 | lab2_05 | ОБРАЗЕЦ НОЛЬ | hooded | coldstore | До Первого был нулевой. Его не записали. | to draw |
| 232 | lab2_12 | МАТЬ ОСКОЛКОВ | screamer | crystalgate | Она поёт голосом Третьей. Третьей это не нравится. | to draw |
| 238 | lab2_18 | ДОКТОР РОТ | krasnukh | coldstore | Он сделал копию и себе. Поскромнее не вышло. | to draw |
| 240 | lab2_20 | КОРОНА | boss | crystalgate | Сердце луны надело брата, как корону. | a new shape of the Progenitor, to draw |
| 246 | metro3_06 | ПРОВОДНИЦА | bride | cleanstation | Она предлагает чай и вечный покой. Чай кончился. | to draw |
| 252 | metro3_12 | ПОЛОТЁР | granny | cleanstation | Он ненавидит следы. Ты наследил. | to draw |
| 259 | metro3_19 | ГЛУХАРЬ | sieve | cleanstation | Он не слышит Голоса. Поэтому давно не спит. | to draw |
| 260 | metro3_20 | ВСТРЕЧНЫЙ | boss | pearltrain | Тот же машинист. Только смотрит в другую сторону. | to draw |
| 265 | cemetery3_05 | КАМЕНОТЁС | hooded | boathouse | Он стирал имена. По одному за ночь. | to draw |
| 272 | cemetery3_12 | НЯНЬКА | granny | boathouse | Укачивает пустую коляску. Не даёт подойти. | to draw |
| 280 | cemetery3_20 | БЕЗЫМЯННЫЙ | boss | riverside | В нём все, кого забыли. Он хочет твоё имя. А у тебя его нет. | to draw |
| 285 | drain3_05 | САДОВНИК | diver | aviary | Он вырастил их из одной крошки. Гордится. | to draw |
| 293 | drain3_13 | ТЁТЯ РАЯ | krasnukh | rootcellar | Кормит всех с ложечки. Не спрашивает, чем. | to draw |
| 300 | drain3_20 | КОРНЕВИЩЕ | boss | roots | У него нет глаз. Зато есть все, кого он съел. | to draw |
| 305 | city3_05 | ДВОРНИК | hooded | twinstreet | Метёт мусор. Мусор это ты. | to draw |
| 312 | city3_12 | УЧИТЕЛЬНИЦА | screamer | theatre | Перекличка окончена. Опоздавших она оставляет после уроков. | to draw |
| 320 | city3_20 | МЭР | boss | theatre | Он обещал людям покой. И держит слово за горло. | to draw |
| 325 | base3_05 | СТАРШИНА ШЁПОТ | soldier | port | Он отдаёт приказы одними губами. Их выполняют. | to draw |
| 332 | base3_12 | СВЯЗИСТ | gasman | antenna | Провода растут прямо из него. Все заняты. | to draw |
| 340 | base3_20 | АДМИРАЛ ТИШИНА | boss | shipdeck | Он не выносит ни звука. Даже собственного сердца. Поэтому вынул его. | to draw |
| 345 | lab3_05 | ВАХТЁР | guard | dispatch | Без записки не пустит. С запиской тоже. | to draw |
| 352 | lab3_12 | ЗВУКОРЕЖИССЁР | hooded | studio | Он вырезает лишнее. Ты лишний. | to draw |
| 360 | lab3_20 | ДИКТОР | boss | antenna | Голос остался без человека. И не хочет замолчать. | to draw |
| 366 | metro4_06 | КАССИР | bride | skytrain | Она всё-таки решила дать сдачу. | to draw |
| 370 | metro4_10 | ПРЕДАТЕЛЬ | soldier | skytracks | Он отдал станцию луне за место у окна. | to draw |
| 379 | metro4_19 | СВЕКРОВЬ | granny | skytracks | Самая страшная из всех. Гром даже отступил. | to draw |
| 380 | metro4_20 | ЛУННЫЙ МАШИНИСТ | boss | redtrain | Он пришёл за всеми. Билеты не нужны. | to draw |
| 385 | cemetery4_05 | РАССТРИГА | hooded | chapel | Отпевает всех подряд. Живых тоже. | to draw |
| 392 | cemetery4_12 | БЕЛЫЙ ВОЛК | hound | orchard | Вожак, которого не было. Теперь есть. | to draw |
| 400 | cemetery4_20 | КУРГАН | boss | orchard | Луна подняла сам холм. Вместе с яблонями. | to draw |
| 405 | drain4_05 | ЛОЦМАН | diver | dam | Он ведёт воду на город. Знает каждый затвор. | to draw |
| 412 | drain4_12 | СИРЕНА | screamer | spillway | Поёт про дом. Дома у неё не было. | to draw |
| 419 | drain4_19 | КИТ | krasnukh | dam | Он не помещается в шлюз. И всё-таки. | to draw |
| 420 | drain4_20 | ПРИЛИВ | boss | spillway | Море никогда не было таким злым. И море тут ни при чём. | to draw |
| 425 | base4_05 | ДЕЗЕРТИР | soldier | barricade | Бежал от войны год. Добежал до луны. | to draw |
| 432 | base4_12 | ДЕСАНТНИК | guard | launchpad | Они тоже высадились. Флаг не поставили. | to draw |
| 440 | base4_20 | ЗВЕЗДОПАД | boss | launchpad | Загадай желание. Оно идёт прямо на тебя. | to draw |
| 445 | city4_05 | МЯСНИК С РЫНКА | krasnukh | barricade | Свежее мясо. Он показывает на тебя. | to draw |
| 451 | city4_11 | ЧУЧЕЛО | coffin | rooftops | Набито всем, что люди сожгли бы. | to draw |
| 459 | city4_19 | ЛУННЫЙ ЗВЕРЬ | hound | rooftops | Это не кот. Кошка против. | to draw |
| 460 | city4_20 | КРАСНЫЙ РАССВЕТ | boss | barricade | Солнце так и не взошло. Вместо него взошло это. | to draw |
| 465 | lab4_05 | ДОЗОР | guard | veins | Он охраняет пустоту с начала времён. Ты первый гость. | to draw |
| 471 | lab4_11 | ГОЛОДНАЯ МАТЬ | granny | veins | Она растила их для луны. Одного ей не вернули. | to draw |
| 478 | lab4_18 | ТЕНЬ ПЕРВОГО | soldier | moon | Луна надела его лицо в последний раз. Он просит не медлить. | a new shape of the Progenitor, to draw |
| 480 | lab4_20 | ЛУНА | boss | moonsurface | У неё не было имени. Никто не постучал. | to draw |

Stages with a boss but without a name of his: [(1, 'metro_platform'), (5, 'metro_train'), (21, 'cemetery'), (41, 'checkpoint'), (50, 'halloween'), (61, 'lab_gate'), (101, 'base_yard')].
Bosses of the other modes (arena, boss rush, endless, defence, two players) take bodies from this table too.

## Also to be drawn on 2026-12-25 (user: "everything you added or updated now")
- Expedition: icon of the mode (instead of the map icon), a map background of its own, one icon per kind of place (fight, strong
  enemy, trader, campfire, stash, meeting, master), a picture for each of the 8 meetings, the trader in full height, icons of all
  trophies, curses and legends that borrow another icon now, a card frame per grade.
- Lobby: a background (hideout with three places to stand), an empty place with a plus, the icon of the lobby.
- Friends and profile: icons of friends (two faces), add a friend, invitation, link, search for a partner, profile; a background of
  the profile window; now they borrow the T-shirt, the gift, the target and the hand.
- Tower: 30 places, the picture of the tower for climbing, the top reward. The floors are chosen (below) and playable with borrowed places.

## Pictures for the STORY tab (user, 2026-12-25: later, after the bosses and the tower)
- A drawn picture for every scene of the story, shown on its card in the tab and behind the talk itself, so that the tab is
  interesting and beautiful; one cover per act.
- Icons: friends, search for a partner, "upload a photo" (they borrow the T-shirt, the target and the gift now).

## The thirty floors of the Tower (one drawn place and one window picture each, six original masters)
The picture of a floor shows what its line says. Data: `assets/data/arena.json`, tower.floors; the climb is `src/spire_screen.gd`.

| # | Floor | Line | Master |
|---|---|---|---|
| 1 | Вестибюль | Лифт не работает. Лестница работает против тебя. |  |
| 2 | Гардероб | Пальто шевелятся. В некоторых ещё кто-то есть. |  |
| 3 | Почта мёртвых | Письма не дошли. Адресаты пришли за ними сами. |  |
| 4 | Кухня | Суп варится третий месяц. Повар всё ещё пробует. |  |
| 5 | Шахта лифта | Кнопку вызова нажал не ты. Но едут к тебе. | ЛИФТЁР |
| 6 | Прачечная | Саваны стирают отдельно. Красное тоже отдельно. |  |
| 7 | Студия эха | Здесь записывали тишину. Потом кто-то закричал. |  |
| 8 | Детская | Игрушки заведены. Завёл их не ты. |  |
| 9 | Аквариум | Стекло треснуло ещё до тебя. Рыбы научились ходить. |  |
| 10 | Зимний сад | Цветы поливали каждый день. Не водой. | САДОВНИК НОЧИ |
| 11 | Кинозал | Сеанс давно закончился. Зрители остались. |  |
| 12 | Музей льда | Экспонаты просили не трогать. Теперь трогают сами. |  |
| 13 | Тринадцатый этаж | На кнопках его нет. На лестнице он есть. |  |
| 14 | Лазарет | Приём без очереди. Выписки не бывает. |  |
| 15 | Театр кукол | Главную роль дали тебе. Реплик нет, только пульс. | ПРИМА |
| 16 | Морозильник | Дверь закрывается снаружи. Обычно. |  |
| 17 | Каток под крышей | Музыка играет для тех, кто уже не упадёт. |  |
| 18 | Птичник | Птицы улетели. Клетки заняты. |  |
| 19 | Часовня на ветру | Венчают всех, кто вошёл. По очереди и друг с другом. |  |
| 20 | Часовой механизм | Часы стоят. Часовщик всё ещё ходит. | ЧАСОВЩИК |
| 21 | Соты | Мёд тёплый. Лучше не думать, почему. |  |
| 22 | Кольцевой зал | Идёшь прямо и видишь впереди свою спину. |  |
| 23 | Карцер | Дверь заперли от тех, кто внутри. Ты внутри. |  |
| 24 | Арсенал великанов | Всё оружие здесь не по руке. Великаны по руке. |  |
| 25 | Сердце башни | Башня живая. Ты сейчас в самом горячем месте. | СЕРДЦЕ БАШНИ |
| 26 | Обсерватория | Луну отсюда видно хорошо. Ей тебя тоже. |  |
| 27 | Антенная | Отсюда всем желали спокойной ночи. Навсегда. |  |
| 28 | Лестница в облаках | Стены кончились, этажи нет. Вниз не смотри. |  |
| 29 | Последняя дверь | За ней тихо. Так тихо бывает, когда ждут. |  |
| 30 | Крыша мира | Выше только луна. И тот, кто тебя звал. | ХОЗЯИН БАШНИ |

Also: the stone of the tower and its roof, the sky (street, clouds, stars), the heap of crystals on the top, an icon of the mode.

## The boss hunt (four huge original bosses, `assets/data/hunt.json`)
Until they are drawn, the hunt borrows the bodies krasnukh, stoker, boss and bellman. Each needs a sheet of its own: idle,
wind-up, blow, stagger with an open chest, back turned, and the look of phases 2 and 3 (torn clothes, glowing infected tissue).
The five parts (head, far arm, working arm, back, chest) must be readable, and the arms and the head separable.

| Boss | Idea of the look |
|---|---|
| Мясник Третьего Цеха | A mountain of a man in a butcher's apron, a hook on a chain in the far hand, a cleaver as big as a door in the other |
| Кочегар Последнего Рейса | Half man, half locomotive boiler: a furnace door in the chest, a coal shovel, pipes on the back |
| Король Под Корнями | A crown of roots grown into the skull, a cloak of roots, long claws, a hidden heart in the back |
| Звонарь Конца | A hooded giant with a cracked church bell on a chain; the clapper hangs in the chest |

Also: the hunt board (wood, posters, pins, red thread), four photographs for the posters, four arenas in two states (whole and
broken: a fallen wall, fire, growth), a picture of the way to the hunting ground, a trophy for each boss, an icon for each part.

## DEAD ROYALE (all of it is drawn in code now, src/royale_look.gd)
1. **Poses of the five heroes: lying down and crouching** (the user: the one lying down looks awful). Lying: on the belly, propped on the elbows, gun forward, legs stretched out behind; crawling needs 2-4 frames of the legs. Crouching: one knee down, body low, gun forward; 2-4 frames of a crouched walk.
2. Two new places: gas station, factory (now `highway` and `warehouse` stand in for them).
3. Ways out: gate, tunnel, bridge, sliding steel door, metro stairs; each open and overgrown with infection.
4. Cover per place: gravestone, waste bin, tyres, sandbags, lab crate, concrete block; and broken.
5. Places to hide: bush, torn tarpaulin. Manhole, boarded door (shut, burst open).
6. Infected nest, army radio, infected lorry, supply crate with a parachute.
7. Fog of the infection: a wall, clouds, spores and growths for walls and floor.
8. Icons: crouch, lie down, hide, radio, passage; the picture of the mode for its card.
