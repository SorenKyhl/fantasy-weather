# The design system of the game screens

The look of the game lives in one folder, [lib/game/design](../../lib/game/design). A screen composes its components and its tokens, and builds no colour, text style, size, shadow or blur of its own. Tests read the source and fail when a screen breaks that. This page lists the tokens, the components with one picture each, the rules, and how to add a component.

`make check` (from `app/`) runs every check. `make hooks` makes git run it before each push.

## Tokens

One file for each kind, all exported by [design.dart](../../lib/game/design/design.dart).

| File | Holds |
| --- | --- |
| [colors.dart](../../lib/game/design/colors.dart) | `Ink`: colour roles. A screen names a role, never a hex value. |
| [type.dart](../../lib/game/design/type.dart) | `Txt`: the type scale, 53 named styles. `.tint(role)` gives a style another colour. |
| [space.dart](../../lib/game/design/space.dart) | `Space`: the spacing scale. `Sizes`: sizes with a name. `Gap.h` and `Gap.w`: a gap in a column or a row. |
| [shape.dart](../../lib/game/design/shape.dart) | `Corners`: corner radii. |
| [effects.dart](../../lib/game/design/effects.dart) | `Effects`: the glass blur, the sheet shadow, the shade behind the scores. |
| [motion.dart](../../lib/game/design/motion.dart) | `Motion`: durations, the curves, the sheet's spring, the popover's spring, and `unless(reduced, time)` for Reduce Motion. |
| [haptics.dart](../../lib/game/design/haptics.dart) | `Haptic` and `Haptics.play`: what the phone's motor says for a touch. The only file that calls the system's haptics. |

### Colour roles

| Role | Value | Use |
| --- | --- | --- |
| `Ink.space` | `#000000` | Space behind the globe. |
| `Ink.ground` | `#18202F` | A sheet that covers the globe. |
| `Ink.bar` | `#0F1522` | The tab bar over a list, and ink on an accent fill. |
| `Ink.card` | `#212B3C` | A card, a round button, a slate button. |
| `Ink.line` | `#36435A` | An outline, and the tag of a city that sits out. |
| `Ink.rule` | `#2A3548` | A hairline between rows. |
| `Ink.text` | `#FFFFFF` | A hairline between rows. |
| `Ink.soft` | `#A5B1C6` | Second in rank: the other team, a second line. |
| `Ink.dim` | `#74819A` | Third in rank: a column label, the lower score. |
| `Ink.accent` | `#00CEB8` | The manager's own team, and the one action of a screen. |
| `Ink.accentBright` | `#3BE6D2` | The accent as text on a dark ground. |
| `Ink.accentWash` | `#00CEB8` at 16% | A quiet fill behind accent text. |
| `Ink.accentPicked` | `#00CEB8` at 12% | The fill of a picked row. |
| `Ink.notice` | `#FFC53D` | A deadline, a refusal, and the "any weather" place. |
| `Ink.pill` | `#0F1522` at 90% | A label on the globe. |
| `Ink.control` | `#0F1522` at 95% | The weather switch on the globe. |
| `Ink.floating` | `#0F1522` at 80% | A round button that floats on the globe. |
| `Ink.deep` | `#0B101A` | Behind My cities and League, under the dim globe. |
| `Ink.glassSheet` | `#18202F` at 80% | The glass of the rows sheet and of the tab bar over the live globe. |
| `Ink.glassBar` | `#0F1522` at 65% | The glass of the rows sheet and of the tab bar over the live globe. |
| `Ink.panel` | `#212B3C` at 85% | A card over the dim globe. |
| `Ink.pop` | `#2B3850` | A card that pops over a screen. |
| `Ink.away` | `#5B6880` | The other team's share of the score bar. |
| `Ink.grabber` | `#FFFFFF` at 40% | The handle of a sheet. |
| `Ink.edge` | `#FFFFFF` at 14% | The top edge of a glass sheet. |
| `Ink.scrim` | `#000000` at 45% | Dims a screen behind a card, and deeper behind a sheet. |
| `Ink.scrimDeep` | `#000000` at 60% | Dims a screen behind a card, and deeper behind a sheet. |
| `Ink.shadeTop` | `#000000` at 90% | The shade behind the scores, from the top of the screen down. |
| `Ink.shadeMid` | `#000000` at 70% | The shade behind the scores, from the top of the screen down. |
| `Ink.clear` | `#000000` at 0% | The shade behind the scores, from the top of the screen down. |
| `Ink.metric(metric)` | rain `#5B9DFF`, snow `#7FE3F5`, temp `#FF8E6B` | The fill of a bar and of a tag is its weather type. |
| `Ink.slot(slot)` | the weather colour, `Ink.notice` for any weather, `Ink.line` for sits out | The colour of a place's tag. |

Teal is the manager's own team. The opponent is white, never coral.

### Type scale

Nunito for names, labels, tabs and buttons. Inter for scores and measurements (the `num` styles). The numbers are family, size/line height and weight.

| Style | Font | Use |
| --- | --- | --- |
| `Txt.body` | Nunito 15/20, 800 | A name in a list. |
| `Txt.bodyBlack` | Nunito 15/20, 900 | A group title. |
| `Txt.bodySoft` | Nunito 14/20, 700 | A paragraph in a card. |
| `Txt.button` | Nunito 16/20, 900 | A button. |
| `Txt.caption` | Nunito 12/16, 700 | A second line under a name. |
| `Txt.captionBlack` | Nunito 12/16, 900 | Today among the day letters. |
| `Txt.captionBold` | Nunito 12/16, 800 | A legend entry, a label on the globe, a day letter. |
| `Txt.chip` | Nunito 13/16, 900 | A picked city in the draft strip. |
| `Txt.cityTitle` | Nunito 28/32, 900 | A city name on its card. |
| `Txt.guess` | Nunito 18/26, 800 | The sentence of the app's guess. |
| `Txt.guessBlack` | Nunito 18/26, 900 | The chance to win. |
| `Txt.heading` | Nunito 18/24, 900 | A league name, a card heading. |
| `Txt.joiner` | Nunito 22/40, 800 | "to" between two scores. |
| `Txt.lead` | Nunito 17/24, 800 | One sentence that explains. |
| `Txt.leadBlack` | Nunito 17/24, 900 | One sentence, heaviest. |
| `Txt.link` | Nunito 13/18, 800 | A text link. |
| `Txt.mark` | Nunito 12/14, 900 | The league mark. |
| `Txt.mono` | Inter 11/15, 600 | A measurement readout for review. |
| `Txt.note` | Nunito 13/16, 800 | "Saved". |
| `Txt.numBest` | Inter 18/24, 900 | The best city's points. |
| `Txt.numCallout` | Inter 13/16, 900 | An amount beside a bar. |
| `Txt.numCell` | Inter 17/22, 800 | A measurement in a cell. |
| `Txt.numCity` | Inter 40/44, 900 | A city's points on its card. |
| `Txt.numGame` | Inter 14/18, 700 | The lower score of another game. |
| `Txt.numGameWin` | Inter 14/18, 900 | The higher score of another game. |
| `Txt.numGuess` | Inter 16/22, 800 | A guess in My cities. |
| `Txt.numHero` | Inter 30/34, 900 | A guess at the top of a sheet. |
| `Txt.numInline` | Inter 15/20, 900 | A score inside a sentence. |
| `Txt.numInlineLarge` | Inter 18/26, 900 | A final inside the guess. |
| `Txt.numLabel` | Inter 12/16, 800 | Points in a label on the globe. |
| `Txt.numPlace` | Inter 13/18, 700 | A place in the table. |
| `Txt.numResult` | Inter 34/40, 900 | The result's scores. |
| `Txt.numRow` | Inter 17/22, 700 | The lower points of a row. |
| `Txt.numRowWin` | Inter 17/22, 900 | The higher points of a row. |
| `Txt.numScore` | Inter 26/30, 900 | A team score. |
| `Txt.numSwap` | Inter 15/22, 800 | A guess in the swap sheet. |
| `Txt.numTable` | Inter 14/18, 700 | A record in the table. |
| `Txt.numTableBold` | Inter 14/18, 800 | Points in the table. |
| `Txt.numTiny` | Inter 11/14, 800 | The number of an open pick. |
| `Txt.pageTitle` | Nunito 20/26, 900 | The title of a page above a tab. |
| `Txt.result` | Nunito 72/76, 900 | "You won." |
| `Txt.row` | Nunito 16/22, 800 | A name in a tall row. |
| `Txt.screenTitle` | Nunito 26/32, 900 | The title of a tab. |
| `Txt.sheetTitle` | Nunito 26/28, 900 | A city name in the swap sheet. |
| `Txt.small` | Nunito 14/18, 800 | Small text: a banner, a name beside a score. |
| `Txt.smallBlack` | Nunito 14/18, 900 | Small text, heaviest: "You", the chosen weather. |
| `Txt.tab` | Nunito 11/14, 800 | A tab label. |
| `Txt.tag` | Nunito 10/14, 900 | A place tag and a column label, in capitals. |
| `Txt.tagLarge` | Nunito 11/14, 900 | A large tag and a pill in capitals. |
| `Txt.tagTiny` | Nunito 10/14, 900 | The YOU tag. |
| `Txt.turn` | Nunito 28/34, 900 | "Your turn". |
| `Txt.turnQuiet` | Nunito 20/34, 900 | Another team's turn in the draft. |
| `Txt.verdict` | Nunito 30/36, 900 | Who leads. |

### Spacing, corners, motion

- **`Space`**: 2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 36. `Space.screen` (16) is the side margin of a screen, `Space.sheet` (20) of a sheet.
- **`Sizes`**: a size that is not on the scale gets a name here, with a comment that says what it is.
- **`Corners`**: 3 (legend key), 6 (tag), 9 (league mark), 12 and 14 (a row that can be picked), 16 (card, banner), 20 (card with a paragraph), 24 (top of a sheet), pill.
- **`Motion`**: `quick` 160 ms (a layer or page fades), `fill` 180 ms (weather switch), `labelsOut` 120 ms and `labelsIn` 220 ms (labels on the globe), `week` 300 ms (another week: the scores roll and the rows cross-fade), `press` 140 ms and `pressed` 0.97 (a control under a finger), `grow` 220 ms and `small` 0.94 (a popover or a banner that grows), `arrive` (a firm stop for a part that moves), `pop` (the popover's spring, no overshoot), `reducedFade` 180 ms, the spring `settle` (stiffness 320, damping ratio 0.92).

## Components

57 components, one file each in [lib/game/design/components](../../lib/game/design/components). The pictures are the golden files of the gallery: the test suite draws them, so they are always the current look.

- **`ActionBanner`** ([action_banner.dart](../../lib/game/design/components/action_banner.dart)): One line that offers one action: the best lineup, or Undo after a swap.
- **`Appear`** ([appear.dart](../../lib/game/design/components/appear.dart)): A part that comes and goes: a banner, a line of notice, a "Saved" mark. It grows from its origin and makes its room as it grows. With Reduce Motion it fades.
- **`BarCallout`** ([callouts.dart](../../lib/game/design/components/callouts.dart)): An amount beside the top of a bar.
- **`BarLegend`** ([bar_legend.dart](../../lib/game/design/components/bar_legend.dart)): Solid = this week, outline = normal, in the metric's colour.
- **`BottomBar`** ([bottom_bar.dart](../../lib/game/design/components/bottom_bar.dart)): The bar at the foot of a screen with no tab bar: one action.
- **`CapsPill`** ([caps_pill.dart](../../lib/game/design/components/caps_pill.dart)): A short label in capitals in a pill: the week, the pick number.
- **`ChipButton`** ([chip_button.dart](../../lib/game/design/components/chip_button.dart)): A chip that does something: the week (it opens the week menu). Its text is teal when the week it names is not the week in play. It gets a little smaller under a finger.
- **`ChoiceRow`** ([choice_row.dart](../../lib/game/design/components/choice_row.dart)): One of my cities as a choice: its place, its guess, and a mark when it is the one chosen.
- **`CityHead`** ([city_head.dart](../../lib/game/design/components/city_head.dart)): The head of the city card: the name, the place (a tap explains it), whose city it is, and its points.
- **`CityLabel`** ([city_label.dart](../../lib/game/design/components/city_label.dart)): A city's name and points, pinned beside its bar.
- **`CityRow`** ([city_row.dart](../../lib/game/design/components/city_row.dart)): One of my cities next week: its place, its weather ahead, the app's guess.
- **`ColumnLabel`** ([column_label.dart](../../lib/game/design/components/column_label.dart)): A small heading over a column of numbers.
- **`CountText`** ([count_text.dart](../../lib/game/design/components/count_text.dart)): A number that rolls to a new value digit by digit, up when it grows and down when it falls. Its colour and its width move with it. With Reduce Motion the digits cross-fade.
- **`DayBars`** ([day_bars.dart](../../lib/game/design/components/day_bars.dart)): Monday to Sunday.
- **`Crowned`** ([crowned.dart](../../lib/game/design/components/crowned.dart)): A small crown balanced on a top corner of its child: the winner's score of a week that ended.
- **`DayBar`** ([day_bar.dart](../../lib/game/design/components/day_bar.dart)): One day of `DayBars`: a bar, a flat line for a zero, a dashed outline for no report.
- **`GlobeVeil`** ([surfaces.dart](../../lib/game/design/components/surfaces.dart)): The live globe behind My cities and League: dim, with a slight blur.
- **`Hold`** ([tap.dart](../../lib/game/design/components/tap.dart)): A finger that stays down on a part and can slide over it. It ticks when the hold starts.
- **`FactRow`** ([fact_row.dart](../../lib/game/design/components/fact_row.dart)): One fact between two hairlines: a label and its value, or one sentence.
- **`FreeCityHead`** ([free_city_head.dart](../../lib/game/design/components/free_city_head.dart)): The head of the swap sheet: a free city and the app's guess for it.
- **`FreeRow`** ([free_row.dart](../../lib/game/design/components/free_row.dart)): A city in a list of all cities: one line under its name, the app's guess, and an action when it is free.
- **`GameIconView`** ([game_icon.dart](../../lib/game/design/components/game_icon.dart)): One of the line icons, in a colour role.
- **`GameRow`** ([game_row.dart](../../lib/game/design/components/game_row.dart)): Another game of the week: two teams and their scores, the higher one brighter.
- **`GameTabBar`** ([game_tab_bar.dart](../../lib/game/design/components/game_tab_bar.dart)): The three tabs.
- **`Glass`** ([surfaces.dart](../../lib/game/design/components/surfaces.dart)): Glass over the live globe: a blur of what is behind, under a tint.
- **`Grabber`** ([grabber.dart](../../lib/game/design/components/grabber.dart)): The handle of a sheet.
- **`GroupTitle`** ([group_title.dart](../../lib/game/design/components/group_title.dart)): The title of a group of rows, and the label of its number column.
- **`GuessCard`** ([guess_card.dart](../../lib/game/design/components/guess_card.dart)): The finals the app expects, in a popover whose caret points at the tapped score. It grows from the caret's tip, and the caret slides when the other score is tapped.
- **`InfoCard`** ([info_card.dart](../../lib/game/design/components/info_card.dart)): A heading and a short paragraph on a card.
- **`LeagueTitle`** ([league_title.dart](../../lib/game/design/components/league_title.dart)): The league mark and name, at the top of League.
- **`LinkRow`** ([link_row.dart](../../lib/game/design/components/link_row.dart)): A full-width row that opens something: text, then a chevron.
- **`MetricSwitch`** ([metric_switch.dart](../../lib/game/design/components/metric_switch.dart)): All / Rain / Snow / Temp: chooses what the globe's bars measure. "All" is each bar in the weather of its own place.
- **`NoticeLine`** ([notice_line.dart](../../lib/game/design/components/notice_line.dart)): Why the last tap changed nothing, in the notice colour.
- **`PickChip`** ([pick_chip.dart](../../lib/game/design/components/pick_chip.dart)): A city the manager picked, in the draft's strip.
- **`PickRow`** ([pick_row.dart](../../lib/game/design/components/pick_row.dart)): A city that can be picked in the draft: its best weather type and what it usually scores in a week.
- **`PickSlot`** ([pick_slot.dart](../../lib/game/design/components/pick_slot.dart)): A pick still to make: its number in a ring.
- **`PillButton`** ([pill_button.dart](../../lib/game/design/components/pill_button.dart)): A 54-point pill: teal for the one action, slate for the other.
- **`Readout`** ([callouts.dart](../../lib/game/design/components/callouts.dart)): A readout of a measurement, for review.
- **`ReasonLine`** ([reason_line.dart](../../lib/game/design/components/reason_line.dart)): One sentence that explains, with room for a second line.
- **`RoundButton`** ([round_button.dart](../../lib/game/design/components/round_button.dart)): A round button with one icon: back, add.
- **`ScoreShade`** ([surfaces.dart](../../lib/game/design/components/surfaces.dart)): The shade behind the scores, so type stays readable on a bright globe.
- **`ScoreBar`** ([score_bar.dart](../../lib/game/design/components/score_bar.dart)): The header of This week in two lines: "You", the week chip and the other team's name, then the two scores with the lead and a hairline bar of the shares.
- **`ScreenTitle`** ([screen_title.dart](../../lib/game/design/components/screen_title.dart)): The title of a tab, one line under it, and a "Saved" mark at its end.
- **`Scrim`** ([surfaces.dart](../../lib/game/design/components/surfaces.dart)): Dims what is behind a card or a sheet.
- **`ShareBar`** ([share_bar.dart](../../lib/game/design/components/share_bar.dart)): The two shares of the points as a hairline in two colours. It slides to a new split.
- **`SheetSurface`** ([surfaces.dart](../../lib/game/design/components/surfaces.dart)): A solid sheet that rises over a screen, round at its top.
- **`SlotTag`** ([slot_tag.dart](../../lib/game/design/components/slot_tag.dart)): The place a city holds: RAIN, SNOW, TEMP, ANY WEATHER or SITS OUT.
- **`StandingRow`** ([standing_row.dart](../../lib/game/design/components/standing_row.dart)): A team in the table: place, name, record and points.
- **`StatCells`** ([stat_cells.dart](../../lib/game/design/components/stat_cells.dart)): This week, normal, and one against the other.
- **`SubPage`** ([sub_page.dart](../../lib/game/design/components/sub_page.dart)): A page above a tab: back, a title, then its list.
- **`SummaryCard`** ([summary_card.dart](../../lib/game/design/components/summary_card.dart)): One line that opens something: a soft lead, the fact, a number.
- **`SystemMenu`** ([system_menu.dart](../../lib/game/design/components/system_menu.dart)): The system pull-down menu of iOS on a control. In a widget test only the control shows.
- **`Tap`**, **`Pressed`** and **`Hold`** ([tap.dart](../../lib/game/design/components/tap.dart)): The one way to make a tap target. `Tap` takes a required `id` (`page.control`), gives the tap its haptic and its record (`client.ui.tapped` with the id as `control`), then calls `onTap`. With `press` the part gets smaller (0.97) while a finger is on it. `Hold` records one `client.ui.held` when the finger lifts.
- **`Drag`** and **`Finger`** ([drag.dart](../../lib/game/design/components/drag.dart)): The one way to hear a drag. The owner moves its part; `Drag` records one `client.ui.dragged` at finger-up with what the drag did, and nothing while it moves. `Finger` says when a finger is on a part that lies under a system control.
- **`Telemetry`** ([telemetry.dart](../../lib/game/design/telemetry.dart)): The one door for the record of what a person does. A screen never talks to the tracker.
- **`TableHead`** ([table_head.dart](../../lib/game/design/components/table_head.dart)): The column labels over the table.
- **`TagPill`** ([tag_pill.dart](../../lib/game/design/components/tag_pill.dart)): A word in capitals on a small fill: a place, "YOU", "FREE".
- **`TitleRow`** ([title_row.dart](../../lib/game/design/components/title_row.dart)): The title of a screen that has no tab, with one thing at its end.
- **`ValueRow`** ([value_row.dart](../../lib/game/design/components/value_row.dart)): A soft label and one number, under a hairline: the foot of a card.
- **`WaveReveal`** ([wave_reveal.dart](../../lib/game/design/components/wave_reveal.dart)): One pass of teal light from the left edge, behind a headline, in 684 ms. It is light only: it bends nothing, takes no touch and the text above it stays plain text. It plays only when its shader and its word come in 160 ms; later, and with Reduce Motion, nothing plays. The only file that imports the package [flutter_distortion_waves](https://github.com/michaelmcroskey/flutter_distortion_waves) (git, tag v0.1.0, MIT). The package's two licence texts go into the app's licence list at build time.
- **`WeekMenu`** ([week_menu.dart](../../lib/game/design/components/week_menu.dart)): A pull-down menu drawn in Flutter, with the lines of the system menu. It stands in where the system menu cannot run: a widget test.
- **`WeekRow`** ([week_row.dart](../../lib/game/design/components/week_row.dart)): My city and theirs in one place of the lineup. In the list the whole row is one target where the two can be compared. As the caption of a duel, each name opens its city and the scores go back to the list.
- **`WeekRows`** ([week_rows.dart](../../lib/game/design/components/week_rows.dart)): The rows of This week in a glass sheet: a grabber, then my city and theirs for each place.

Three files in [lib/game/design/layout](../../lib/game/design/layout) place other widgets and draw nothing of their own: `globe_labels.dart` (where a label sits beside its bar), `layer_fades.dart` (a layer that fades with the city card) and `ends_and_centre.dart` (one line with a part at each end and a part in the true centre).

### The gallery

In the app: League, Settings, Components. It shows every component in every state from one list, [gallery.dart](../../lib/game/gallery.dart). [gallery_test.dart](../../test/game/gallery_test.dart) holds one golden for each entry.

| Component | State | Picture |
| --- | --- | --- |
| `SlotTag` | Every place | ![SlotTag](../../test/game/goldens/components/slottag-every-place.png) |
| `TagPill` | Three sizes | ![TagPill](../../test/game/goldens/components/tagpill-three-sizes.png) |
| `CapsPill` | Plain and accent | ![CapsPill](../../test/game/goldens/components/capspill-plain-and-accent.png) |
| `PillButton` | Primary | ![PillButton](../../test/game/goldens/components/pillbutton-primary.png) |
| `PillButton` | Slate and small | ![PillButton](../../test/game/goldens/components/pillbutton-slate-and-small.png) |
| `RoundButton` | Back, add | ![RoundButton](../../test/game/goldens/components/roundbutton-back-add.png) |
| `GameIconView` | Every icon | ![GameIconView](../../test/game/goldens/components/gameiconview-every-icon.png) |
| `LinkRow` | One row | ![LinkRow](../../test/game/goldens/components/linkrow-one-row.png) |
| `ColumnLabel` | One label | ![ColumnLabel](../../test/game/goldens/components/columnlabel-one-label.png) |
| `GroupTitle` | With and without a column | ![GroupTitle](../../test/game/goldens/components/grouptitle-with-and-without-a-column.png) |
| `ScreenTitle` | With a deadline, saved | ![ScreenTitle](../../test/game/goldens/components/screentitle-with-a-deadline-saved.png) |
| `TitleRow` | My turn | ![TitleRow](../../test/game/goldens/components/titlerow-my-turn.png) |
| `TitleRow` | Another team | ![TitleRow](../../test/game/goldens/components/titlerow-another-team.png) |
| `Grabber` | One handle | ![Grabber](../../test/game/goldens/components/grabber-one-handle.png) |
| `GuessCard` | The caret under my score | ![GuessCard](../../test/game/goldens/components/guesscard-the-caret-under-my-score.png) |
| `GuessCard` | The caret under their score | ![GuessCard](../../test/game/goldens/components/guesscard-the-caret-under-their-score.png) |
| `ShareBar` | Ahead | ![ShareBar](../../test/game/goldens/components/sharebar-ahead.png) |
| `Tap` | A target that gets smaller under a finger | ![Tap](../../test/game/goldens/components/tap-a-target-that-gets-smaller-under-a-finger.png) |
| `Appear` | A line that has come | ![Appear](../../test/game/goldens/components/appear-a-line-that-has-come.png) |
| `WaveReveal` | Behind a win at 176 ms | ![WaveReveal](../../test/game/goldens/components/wavereveal-behind-a-win-at-176-ms.png) |
| `WaveReveal` | Behind a win at 400 ms | ![WaveReveal](../../test/game/goldens/components/wavereveal-behind-a-win-at-400-ms.png) |
| `WaveReveal` | At rest | ![WaveReveal](../../test/game/goldens/components/wavereveal-at-rest.png) |
| `WeekRow` | Ahead, behind, any weather | ![WeekRow](../../test/game/goldens/components/weekrow-ahead-behind-any-weather.png) |
| `WeekRow` | Before the first report | ![WeekRow](../../test/game/goldens/components/weekrow-before-the-first-report.png) |
| `WeekRows` | The tall height | ![WeekRows](../../test/game/goldens/components/weekrows-the-tall-height.png) |
| `CityHead` | Mine | ![CityHead](../../test/game/goldens/components/cityhead-mine.png) |
| `CityHead` | Theirs | ![CityHead](../../test/game/goldens/components/cityhead-theirs.png) |
| `ReasonLine` | The reason and an explanation | ![ReasonLine](../../test/game/goldens/components/reasonline-the-reason-and-an-explanation.png) |
| `StatCells` | Rain | ![StatCells](../../test/game/goldens/components/statcells-rain.png) |
| `StatCells` | Temp | ![StatCells](../../test/game/goldens/components/statcells-temp.png) |
| `DayBars` | A bar, flat lines, a day with no report | ![DayBars](../../test/game/goldens/components/daybars-a-bar-flat-lines-a-day-with-no-report.png) |
| `ValueRow` | The projected finish | ![ValueRow](../../test/game/goldens/components/valuerow-the-projected-finish.png) |
| `ScoreBar` | A pair: each city’s share glows | ![ScoreBar](../../test/game/goldens/components/scorebar-a-pair-each-city-s-share-glows.png) |
| `ActionBanner` | Best lineup | ![ActionBanner](../../test/game/goldens/components/actionbanner-best-lineup.png) |
| `ActionBanner` | After a swap | ![ActionBanner](../../test/game/goldens/components/actionbanner-after-a-swap.png) |
| `NoticeLine` | A refusal | ![NoticeLine](../../test/game/goldens/components/noticeline-a-refusal.png) |
| `CityRow` | Counts, picked, sits out | ![CityRow](../../test/game/goldens/components/cityrow-counts-picked-sits-out.png) |
| `FreeRow` | Free, and held by a team | ![FreeRow](../../test/game/goldens/components/freerow-free-and-held-by-a-team.png) |
| `FreeCityHead` | A free city | ![FreeCityHead](../../test/game/goldens/components/freecityhead-a-free-city.png) |
| `ChoiceRow` | Chosen and not | ![ChoiceRow](../../test/game/goldens/components/choicerow-chosen-and-not.png) |
| `SummaryCard` | Last week | ![SummaryCard](../../test/game/goldens/components/summarycard-last-week.png) |
| `TableHead` | Over two rows | ![TableHead](../../test/game/goldens/components/tablehead-over-two-rows.png) |
| `StandingRow` | With a tied game | ![StandingRow](../../test/game/goldens/components/standingrow-with-a-tied-game.png) |
| `GameRow` | In play and not started | ![GameRow](../../test/game/goldens/components/gamerow-in-play-and-not-started.png) |
| `InfoCard` | A rule | ![InfoCard](../../test/game/goldens/components/infocard-a-rule.png) |
| `FactRow` | A value and a sentence | ![FactRow](../../test/game/goldens/components/factrow-a-value-and-a-sentence.png) |
| `PickRow` | Plain and chosen | ![PickRow](../../test/game/goldens/components/pickrow-plain-and-chosen.png) |
| `PickSlot` | Picked cities and open picks | ![PickSlot](../../test/game/goldens/components/pickslot-picked-cities-and-open-picks.png) |
| `PickChip` | One city | ![PickChip](../../test/game/goldens/components/pickchip-one-city.png) |
| `BottomBar` | One action | ![BottomBar](../../test/game/goldens/components/bottombar-one-action.png) |
| `MetricSwitch` | Snow chosen, with the legend | ![MetricSwitch](../../test/game/goldens/components/metricswitch-snow-chosen-with-the-legend.png) |
| `BarLegend` | Every weather type | ![BarLegend](../../test/game/goldens/components/barlegend-every-weather-type.png) |
| `CityLabel` | Mine, theirs, and no points | ![CityLabel](../../test/game/goldens/components/citylabel-mine-theirs-and-no-points.png) |
| `BarCallout` | Mine and theirs | ![BarCallout](../../test/game/goldens/components/barcallout-mine-and-theirs.png) |
| `Readout` | A measurement | ![Readout](../../test/game/goldens/components/readout-a-measurement.png) |
| `GameTabBar` | Solid, My cities open | ![GameTabBar](../../test/game/goldens/components/gametabbar-solid-my-cities-open.png) |
| `GameTabBar` | Glass, This week open | ![GameTabBar](../../test/game/goldens/components/gametabbar-glass-this-week-open.png) |
| `SubPage` | A title, Back and a link | ![SubPage](../../test/game/goldens/components/subpage-a-title-back-and-a-link.png) |
| `Glass` | Over a bright ground | ![Glass](../../test/game/goldens/components/glass-over-a-bright-ground.png) |
| `SheetSurface` | With its shadow | ![SheetSurface](../../test/game/goldens/components/sheetsurface-with-its-shadow.png) |
| `Scrim` | Light and deep | ![Scrim](../../test/game/goldens/components/scrim-light-and-deep.png) |
| `ScoreShade` | Over a bright ground | ![ScoreShade](../../test/game/goldens/components/scoreshade-over-a-bright-ground.png) |
| `GlobeVeil` | Over a bright ground | ![GlobeVeil](../../test/game/goldens/components/globeveil-over-a-bright-ground.png) |
| `Crowned` | On each corner, and off | ![Crowned](../../test/game/goldens/components/crowned-on-each-corner-and-off.png) |
| `MetricSwitch` | All chosen, under the legend on one line | ![MetricSwitch](../../test/game/goldens/components/metricswitch-all-chosen-under-the-legend-on-one-line.png) |
| `DayBars` | A temperature day held | ![DayBars](../../test/game/goldens/components/daybars-a-temperature-day-held.png) |
| `DayBars` | No report yet | ![DayBars](../../test/game/goldens/components/daybars-no-report-yet.png) |
| `CityHead` | No points yet | ![CityHead](../../test/game/goldens/components/cityhead-no-points-yet.png) |
| `ChipButton` | The week in play, and a week that ended | ![ChipButton](../../test/game/goldens/components/chipbutton-the-week-in-play-and-a-week-that-ended.png) |
| `WeekMenu` | The week in play chosen | ![WeekMenu](../../test/game/goldens/components/weekmenu-the-week-in-play-chosen.png) |
| `WeekRow` | The caption of a duel | ![WeekRow](../../test/game/goldens/components/weekrow-the-caption-of-a-duel.png) |
| `SystemMenu` | Where the system has no menu | ![SystemMenu](../../test/game/goldens/components/systemmenu-where-the-system-has-no-menu.png) |
| `CountText` | A score | ![CountText](../../test/game/goldens/components/counttext-a-score.png) |
| `LeagueTitle` | The league | ![LeagueTitle](../../test/game/goldens/components/leaguetitle-the-league.png) |
| `ScoreBar` | Ahead | ![ScoreBar](../../test/game/goldens/components/scorebar-ahead.png) |
| `ScoreBar` | Behind | ![ScoreBar](../../test/game/goldens/components/scorebar-behind.png) |
| `ScoreBar` | Tied on Monday | ![ScoreBar](../../test/game/goldens/components/scorebar-tied-on-monday.png) |
| `ScoreBar` | A past week that I won | ![ScoreBar](../../test/game/goldens/components/scorebar-a-past-week-that-i-won.png) |
| `ScoreBar` | A long name in a past week that they won | ![ScoreBar](../../test/game/goldens/components/scorebar-a-long-name-in-a-past-week-that-they-won.png) |

## The rules, and what each one catches

All of them are tests in [design_rules_test.dart](../../test/game/design_rules_test.dart). They read the source of `lib/game` and `lib/main.dart`, with comments and the contents of strings taken out first. They have no baseline: one violation fails.

| Rule | Fails on, outside `lib/game/design` | Do this in its place |
| --- | --- | --- |
| No raw colour | `Color(…)`, `Color.fromARGB(…)`, `Colors.`, `CupertinoColors.` | A role of `Ink`. |
| No text style built by hand | `TextStyle(`, `fontSize:`, `fontFamily:`, `letterSpacing:`, `FontVariation` | A style of `Txt`. |
| No shadow and no blur built by hand | `BoxShadow(`, `ImageFilter.`, `MaskFilter.`, `BackdropFilter(` | `Glass`, `SheetShadow`, `Effects`. |
| No number in a padding, a gap, a radius or a duration | A number other than 0 in `EdgeInsets.*(…)`, `SizedBox(width/height/dimension:)`, `Radius.*`, `BorderRadius.*`, `Duration(…)`, `Offset(…)` | `Space`, `Sizes`, `Gap`, `Corners`, `Motion`. |
| No number as a size of a widget | A number other than 0 in `width:`, `height:`, `top:`, `left:`, `right:`, `bottom:`, `radius:`, `size:`, `spacing:` and the like | A name in `space.dart`, or a component. |
| No widget of another kit | `ElevatedButton`, `TextButton`, `IconButton`, `Card`, `Chip`, `ListTile`, `Divider`, `BottomNavigationBar`, `TabBar`, `AppBar`, `Scaffold`, `AlertDialog`, any `Cupertino…` widget, and an import of Material or Cupertino (only `main.dart` may have `CupertinoApp`) | The component. |
| No print | `print(`, `debugPrint(` anywhere in the game | The game has no logger yet. |
| Copy rules | In any string: "please", "sorry", "successfully", "Failed to", "Error", "simply", "just", "easily", an exclamation mark, a straight apostrophe, three periods, "Note:" | The ui-copy rules. |
| Every component is in the gallery and in a screen | A widget in `design/components` that no other file uses, or that the gallery does not show | Delete it, or use it. |
| Every other design file is used | A token class or a layout helper that nothing uses | Delete it. |
| A screen declares pages, not parts | Outside `design`: a private widget, painter or layout delegate, or a widget whose name ends in Row, Card, Tag, Pill, Button, Banner, Header, Tile, Chip, Cell, Label, Bar, Title or Badge | Move it to `design/components` and add it to the gallery. |
| No block of code is written twice | Eight lines in a row that are the same in two places of `lib/game` (lines of brackets and imports do not count) | One component, or one function. |
| A gesture has one door | In any file but `tap.dart` and `drag.dart`: a `GestureDetector`, `Listener`, `RawGestureDetector`, `CupertinoButton` or `InkWell` | `Tap`, `Hold`, `Drag` or `Finger`. A drag is no exception. |
| A tap, a hold and a drag have a name | A `Tap(`, `Hold(` or `Drag(` with no `id:`; an id that is not `page.control` in lower case; two controls with one id in a file | Give it an id, and add it to the Controls table of `backend/docs/events.md`. |
| The tracker has one door | `.track(` outside `lib/game/backend/` (one call in `main.dart` is the door's sink); a screen that imports `tracker.dart` | `Telemetry.event`, or `GameController.onEvent`. |
| Every event name and control id is in the catalog | A `client.*` name or a control id in the code that `backend/docs/events.md` does not list, or the reverse | Change both in one commit. |
| The phone's motor has one door | `HapticFeedback` in any file but `haptics.dart` | `Haptics.play(Haptic.…)`. |
| A silent tap says who speaks for it | `Haptic.none` with no comment on the line above it | A comment that names the owner: the globe, or the controller. |
| The wave package has one door, at a pinned version | An import of `flutter_distortion_waves` in any file but `wave_reveal.dart`, or a `pubspec.yaml` without the git tag `v0.1.0` | `WaveReveal`. |
| A file stays small enough to read | A screen over 800 lines, a component over 200 lines | Split it. |

`perf.dart` (the scripted routes of the frame measurements) may hold numbers: it times a scripted finger.

Also: `lib/game` and `test/game` have their own [analysis options](../../lib/game/analysis_options.yaml): strict casts, strict inference, strict raw types, unused code and dead code as errors, and a chosen lint set (const where possible, no unawaited future, no dynamic call, final locals, declared return types). `flutter analyze` fails on any finding. The globe's code keeps the app's own options.

### Haptics

One vocabulary, in [haptics.dart](../../lib/game/design/haptics.dart). One owner for each touch.

| Word | The phone gives | For |
| --- | --- | --- |
| `Haptic.select` | Selection tick | A tap that chooses or goes somewhere: a tab, a row, a chip, a line of a menu, a pill, a city name, a score. The default of `Tap`. |
| `Haptic.rest` | Light impact | A sheet that a finger let go comes to a rest height. Not for a sheet that closes, and not for a tap on a sheet. |
| `Haptic.confirm` | Medium impact | The button that makes a change: Swap, "Use it", Undo, Pick. |
| `Haptic.success` | Success | "Saved" after the second tap of an exchange in My cities. |
| `Haptic.warning` | Warning | The tap changed nothing and a line says why. |
| `Haptic.none` | Nothing | Another owner speaks: the globe (a bar, a pair of a duel), or the controller (a row of My cities, where the outcome decides the word). |

### Motion: what moves, and how it is tested

Each value and each size that changes has a move: scores and guesses roll (`CountText`), the lead and the share bar move with them, a banner and a notice grow into the list (`Appear`), a row of My cities slides to its new place (`Moves`), another city in an open card cross-fades, a sheet goes to a detent with a spring. [motion_test.dart](../../test/game/motion_test.dart) stops in the middle of each of these changes and reads the frame: the value must be between the old one and the new one.

The shell also draws once what a first page open would pay for (`WarmUp` in [warm_up.dart](../../lib/game/design/layout/warm_up.dart)): the wave and the result's glyphs, almost clear, for 100 ms, 1.5 s after the app is ready and only with This week at rest.

### What the rules cannot catch

- A new part that changes with no move. The motion tests name the parts they stop: a part that somebody adds later is not in them. The review of the change must look for it.
- A tap that is made with no detector at all (a raw pointer route, or a platform view). The tap rule reads detectors.

- A widget tree that is built twice with other words: the copy rule needs eight equal lines. Two rows that differ in each line pass.
- A wrong token: `Space.s8` where the design has 12, or `Ink.soft` where it has `Ink.dim`. The goldens of the gallery and of the four screens catch a change, not a wrong first choice.
- A number that is not a size: `flex: 3`, `maxLines: 2`, an opacity, an alignment.
- A size worked out in a variable first (`final gap = 7.0;`) and used by name.
- A string that is true Simplified English and still false, or two words for one concept. A fresh reviewer reads the copy.
- A component with a flag that no screen sets. The gallery shows what exists, so a person can see it there.
- `lib/main.dart` is held to the design rules, not to the strict analysis options, because it is outside `lib/game`.

## How to add a component

1. Look in the gallery first. If a component does the job, use it. If it does almost that, change it for every screen. Do not add a flag for one screen.
2. Write one file in `lib/game/design/components/`, one public widget with a doc comment that says what it is for. Use tokens. A number that is its own measurement may stay in the component.
3. Export it from `design.dart`.
4. Add one `GalleryEntry` for each state to `gallery.dart`.
5. `flutter test test/game/gallery_test.dart --update-goldens`, and look at the new pictures.
6. Use it in a screen, then `make check`. The rules fail if the component is in no screen or not in the gallery.

A new colour, text style or size is a new token: add it to the file of its kind with a comment that says its role, not its value.
