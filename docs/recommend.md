# Song recommendations (Recommender)

`scripts/library/recommender.gd` (`class_name Recommender`) suggests songs for
Mania and Trace. The "For you" tab in `scripts/song_select.gd` recommends only
songs the player has not downloaded. Local maps and scores inform the level and
style profile. Easy, Challenge and Push are stored per mode. Players with fewer
than five runs get Easy suggestions until there is enough history.

## Levels

| Level | Star range (P = own level) | Target |
|---|---|---|
| Easy | P-1.3 .. P-0.3 (always reaches down to 1 star) | P-0.6 |
| Challenge (default) | P .. P+0.6 | P+0.3 |
| Push | P+0.4 .. P+1.3 | P+0.6 |

Online searches allow an extra 0.15 stars on either side of the range.

## Skill per mode

Everything comes from the player's own runs, nothing is tuned to one player.

- **Level P** = the stars at which the player usually reaches rank B to A
  (`PLAY_ACC` 90 %, band 85-95 %). Each run implies a level: its stars, shifted by
  at most +-0.8 stars when its accuracy is outside the B-A band. Failed or aborted
  runs imply at most `stars - 1` and count half.
- **Weighting**: only the newest 60 runs; a run loses half its weight per 45 days
  behind the newest run. A default curve per mode counts like 3 runs, so players
  with fewer than 5 runs get careful suggestions.
- **Accuracy curve**: `acc(stars) = 0.90 - slope * (stars - P)`, slope fitted from
  the runs (0.03-0.15 accuracy per star, default 0.07 counts like 8 runs). Push may
  assume a good day of at most +3 %.
- **Performance**: Mania pp like the game (rosu-pp form:
  `kappa * max(stars-0.15, 0.05)^2.2 * max(0, 5*acc-4)`, 0 pp at 80 %, kappa fitted
  from the player's own pp); other modes `4 * stars^2 * acc^4` points, like the server
  ranking. Top list weighted 0.95^i.

## Style profile

One profile per mode, from that mode's runs, best scores and play counts
(`Recommender.taste`). Weight per map: 1 + 0.5 per replay (up to 4) + 0.5 at
accuracy >= 93 % + 1.5 if it is in a collection, times 0.7-1.0 by length (play time).
Needs 5 played maps with features.

| Part | Source |
|---|---|
| Patterns | note data: streams, jumpstream, jacks, chords, long notes (Mania); jumps, density (others); SV share |
| BPM range, length | 20 %-80 % quantile of the played maps, median length |
| Star range | 20 %-80 % quantile of the played stars (mode stars) |
| Genre, language, tags | `Tags` and `Source` of the .osu (`Recommender.genre_from_tags`) |
| Artist, mapper | map metadata |

Note data and tags are read in the background and cached in `user://rec_style.cfg`.

The header shows the estimated level. The style line shows up to six profile
features, with the full list in a tooltip.

## Online suggestions

- `online_query` uses the target range and favourite genre, falling back to
  `4k` for searches without a genre. For Trace it adjusts the range by the
  median difference between osu! and mode stars on local maps.
- `OnlineBrowser.quiet_search` uses the same mirrors as the Online tab.
  Results are cached for 12 hours in `user://rec_online.cfg`. If fewer than
  eight suggestions remain, the browser requests a second page when available.
  Failed requests pause for 10 minutes.
- `rec_unowned` checks each result against local set IDs and normalized artist
  and title before ranking and paging. The same check runs after downloads and
  imports, including when the mirror results came from cache. If there are no
  matches, the tab shows an empty or offline message.
- `online_rank` picks the closest eligible difficulty per set, rewards style
  matches and popularity, and favours different artists. The novelty penalty
  uses `user://rec_seen.cfg` and expires after 21 days.
- "Show more" cycles through up to six pages of eight songs. Each row shows
  cover art, title, artist, mapper, stars, BPM and a reason. Click the row to
  preview or "Get" to download and select the song.

## Local ranking API

`Recommender.suggest` still supports ranking local candidates for other callers.
The "For you" tab uses `Recommender.online_rank` for all levels.

## Limits

- Stars of different modes are not comparable; every mode has its own curve.
- Mania stars of stored runs come from the caller (`stars_of`); ScoreStore does not keep them.
- Expected performance knows the note style only through the style bonus, not
  through skill per style (stamina vs. precision).
- Genre and language are guessed from tags; maps without tags have none.
- Online stars of non-Mania modes are an estimate (osu! stars minus the median shift).

## Example

For a Mania player at 2.5 stars the targets are 1.9 stars for Easy,
2.8 for Challenge and 3.1 for Push.

## Tests

`tests/run_browser_filter_tests.gd` checks ownership, paging, downloads and cache reuse.

`tests/run_recommender_tests.gd` (synthetic profiles for both modes: beginner, mid, pro, under 5 runs, only fails, 1000 runs; an anonymized real profile; Push; style; filters; determinism;
style profile, reasons, paging, novelty, online candidates and cache with fake data, no network):

    Godot_v4.7-stable_win64_console.exe --headless --audio-driver Dummy --path . --script res://tests/run_recommender_tests.gd
