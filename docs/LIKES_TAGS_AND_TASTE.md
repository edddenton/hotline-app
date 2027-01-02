# Likes, tags, and taste

This is the full note on how Hotline records likes and tags, what those records mean, and how the taste profile is built. It is written from the app code, so a person or a bot can read the files without guessing.

The short owner steps are still in [OWNERS_GUIDE.md](OWNERS_GUIDE.md). Publishing steps are in [PUBLISHING_GUIDE.md](PUBLISHING_GUIDE.md).

Likes and tags are the owner's. Anyone helping with curation may read them. Nobody else writes, merges, "fixes", or deletes them.

## How likes and tags are tracked

### Where the file lives

Each issue has one likes file on MEGA:

`/Hotline/likes/<year>/<issue file name>.likes.json`

Example: `/Hotline/likes/2027/Paisley - Morning Photo Shoot.likes.json`

The app also keeps a copy on the device. Photo IDs look like `Studio/Model/Set/NN`, for example `Lavish/Paisley/Morning Photo Shoot/02`. The model name used later in the taste profile is the second part of that ID.

### The 1.1 likes file

A 1.1 file can contain likes, positive tags, negative tags, and detail tags. A 1.0 file has only `liked` and `ts`. Hotline 1.1 still reads a 1.0 file and treats missing tags as empty. A 1.0 app ignores the extra 1.1 fields. If a 1.0 app later rewrites the same file, it can drop the tags, because 1.0 writes only `liked` and `ts`.

```json
{
  "issue": "Paisley - Morning Photo Shoot",
  "year": "2027",
  "shown": [
    "Lavish/Paisley/Morning Photo Shoot/01",
    "Lavish/Paisley/Morning Photo Shoot/02",
    "Lavish/Paisley/Morning Photo Shoot/03"
  ],
  "callback": true,
  "likes": {
    "Lavish/Paisley/Morning Photo Shoot/02": {
      "liked": true,
      "ts": 1798820000000,
      "tags": {
        "pose": { "on": true, "ts": 1798820000000 },
        "feet": {
          "on": true,
          "ts": 1798820000000,
          "details": {
            "soles": { "on": true, "ts": 1798820000000 }
          }
        }
      }
    },
    "Lavish/Paisley/Morning Photo Shoot/03": {
      "liked": false,
      "ts": 1798820001000,
      "negatives": {
        "bad-lighting": { "on": true, "ts": 1798820001000 }
      }
    }
  }
}
```

| Field | Meaning |
| --- | --- |
| `issue` | Issue file name, without `.html`. |
| `year` | Year folder. |
| `shown` | Every photo ID that was in the issue when it was opened. |
| `callback` | `true` when the issue is a Callback issue. Omitted when false. |
| `lastCall` | `true` when the issue is a Last Call. Omitted when false. A missing field is read as false. |
| `blindPick` | Optional rating of the Blind Pick photo: `photoId`, `rating` from 1 to 5, and `ts`. Omitted when unset. |
| `likes` | One entry per photo that was liked, unliked, or tagged. |
| `liked` | `true` if the photo is liked. |
| `ts` | Time of the like or unlike, in milliseconds. |
| `tags` | Positive tags. Each key is a tag id. |
| `negatives` | Negative tags. Each key is a tag id such as `neg-face` or `bad-lighting`. |
| `on` | `true` if that tag or detail is currently selected. `false` means it was cleared. |
| `details` | Optional sub-tags under Body, Feet, or the matching negative tags. |

Empty `tags` or `negatives` are left out of the written file. A missing `on` is read as selected. A detail may also be stored as a bare timestamp; that is read as selected at that time.

When a Callback issue is opened, the app marks the likes file `callback: true` if it was not already marked.

A Last Call is the annual best-of. Its photos are re-runs from earlier issues. An issue is a Last Call when its HTML contains `var lastCall = true;`, or its `.meta.json` has `"lastCall": true`, or the title or file name contains `Last Call`. When such an issue is opened, the app marks the likes file `lastCall: true` if it was not already marked. Likes and tags in a Last Call still save, sync, merge, and display as usual. Only a Callback issue can set the splash.

### What the buttons do

- A plain like is one tap on the heart. The heart only likes or unlikes. It never opens the tag tray.
- The `#` button, in the enlarged photo view only, opens and closes the tray.
- Picking a positive tag on a photo that is not liked also likes that photo.
- Negative tags never change the like. A photo can be unliked and still carry a negative tag.
- Unliking a photo clears its positive tags and their details. Negative tags stay.
- Turning a positive tag off does not unlike the photo.
- If a file somehow has a positive tag still on while `liked` is false, Hotline treats that photo as liked when it loads the file. It does not drop the tag.

The `#` count is the number of selected tags plus selected details on the current photo.

### When the file is saved and uploaded

A like or tag is written on the device immediately. About 2 seconds later the app uploads that issue's likes file to MEGA. It also uploads when the app goes to the background.

While an issue is open, the app reloads that issue's likes and tags from MEGA about every 45 seconds, and again when the app comes back to the front. That refresh is how a like or tag made on the other device shows up without leaving the issue. It does not rebuild the taste profile.

If the phone is offline, the like stays on the device and uploads when MEGA is reachable again.

### How two copies are merged

MEGA can briefly hold more than one copy of the same likes file. The app merges them. It does not pick one whole file and throw the other away.

- `shown` becomes the union of both lists. A photo ID that appears in either copy stays.
- `callback` is true if either copy says true.
- `lastCall` is true if either copy says true.
- `blindPick` keeps the rating with the newer `ts`.
- For the like itself, the newer photo `ts` wins, including an unlike.
- Each tag, negative tag, and detail is merged on its own timestamp. The newer `ts` for that one choice wins. A newer Pose choice does not erase an older Feet choice.
- If the winning like is an unlike, positive tags whose own `ts` is not newer than that unlike are turned off. A positive tag stamped after the unlike is kept. Negative tags are not cleared by an unlike.
- After that merge, a photo that still has a positive tag on is treated as liked.

Older duplicate copies are moved to the MEGA Rubbish Bin after the merged file is stored. If any copy cannot be read, the app keeps the local file and does not delete the unread copies.

## Tag catalog

If `/Hotline/app/tags.json` is missing, unreadable, or has an empty tag list, the app uses the built-in list below. The same list is built into the issue tray, and the app also sends the current catalog into the open issue.

`tags.json` replaces the whole list. It is not merged tag by tag with the defaults. A missing `callbackMultiplier` is read as 2. The owner may change a label, an explainer, or the multiplier. Keep every `id` the same. Likes files store ids, not labels. A changed id no longer matches old tags.

The app reads `tags.json`. It does not write it.

### Positive tags

All of these are `polarity: positive` and `kind: taste`.

| id | Label | Explainer | Details |
| --- | --- | --- | --- |
| `pose` | Pose | The body position itself works: sitting, lying, kneeling, arched, stretched. Not the camera angle or the expression. | |
| `face` | Face | Her face is attractive in this shot: features and visibility. Not the expression. | |
| `expression` | Expression | The look on her face or the mood: smile, eye contact, playful, calm. | |
| `body` | Body | Her body or build is attractive. Not how the shot shows it; that is Pose or Angle. | `chest` Chest: Chest is part of the appeal. `butt` Butt: Butt is part of the appeal. `stomach` Stomach/abs: Stomach or abs are part of the appeal. `legs` Legs: Legs are part of the appeal. |
| `feet` | Feet | Her feet are especially attractive. Details say which parts are visible and appealing. | `soles` Soles: Soles are visible and appealing. `toes` Toes: Toes are visible and appealing. `arches` Arches: Arches are visible and appealing. |
| `angle` | Angle | The camera position or framing makes the shot: low angle, overhead, close crop. | |
| `setting` | Setting | The location or props add to the photo. | |
| `outfit` | Outfit | What she is wearing, or partly wearing, is part of the appeal. | |

### Negative tags

| id | Label | Polarity | Kind | Explainer | Details |
| --- | --- | --- | --- | --- | --- |
| `neg-face` | Face | negative | taste | Her face is not attractive to Ed in this shot. Counts gently against the model and adds up over time. | |
| `neg-body` | Body | negative | taste | Her body or build is not attractive to Ed. Counts gently against the model and adds up over time. | `chest` Chest: Chest is the part that does not work. `butt` Butt: Butt is the part that does not work. `stomach` Stomach/abs: Stomach or abs are the part that does not work. `legs` Legs: Legs are the part that does not work. |
| `neg-feet` | Feet | negative | taste | Her feet are not attractive to Ed. Quality details are marked separately. | `out-of-focus` Out of focus: Feet are present but soft or blurry. Quality problem; curation would cut this. `cropped` Cropped or hidden: Feet are cut off by the frame or blocked. Quality problem; curation would cut this. `nail-color` Nail color: Nail color is unattractive. Taste, not a quality cut. |
| `expression-off` | Expression off | negative | taste | A blank, forced, or odd face spoils an otherwise good shot. | |
| `bad-lighting` | Bad lighting | negative | quality | Too dark, blown out, or harsh shadows, and it hurts the photo. Curation would cut this. | |

Detail rows have an id, a label, and an explainer. They do not have their own `kind`. The parent tag's `kind` is the catalog field. The detail explainer is what says whether that detail is taste or a quality problem.

## How to read tags

Positive taste tags mean what Ed liked in that photo.

- `body` means her build is attractive in that shot. It does not mean the pose or the camera angle. Those are `pose` and `angle`.
- `feet` means her feet are especially attractive. `soles`, `toes`, and `arches` say which parts were visible and appealing.
- `face` is about features and visibility. `expression` is the look or mood.

Negative tags are not all the same kind of "no".

- Taste negatives are about preference in that shot: `neg-face`, `neg-body`, and `neg-feet` when the parent Feet tag is the preference. `nail-color` is also taste, not a quality cut.
- Quality problems are about that shot, not a dislike of the model: `bad-lighting`, and the Feet details `out-of-focus` and `cropped`.
- `expression-off` is stored as `kind: taste`. Its explainer says a blank, forced, or odd face spoils an otherwise good shot. Read it as a problem with that shot's expression. Do not treat it as a lasting dislike of the model. It does not add the extra model penalty that `neg-face` and `neg-body` add.

A Callback issue counts double in the taste profile, using `callbackMultiplier` (2 unless `tags.json` changes it), except for a repeat as described below.

A Callback repeat is a photo ID that also appears in a likes file that is neither a Callback nor a Last Call. An unliked Callback repeat adds nothing. A liked Callback repeat is a pick: it adds `(callbackMultiplier - 1) * decay(ts)` to that model's liked total and to each positive tag and detail on it. With the default multiplier of 2, that bonus is `1 * decay`. The repeat does not add to the model's shown count. Combinations still count. A negative tag on a liked repeat still subtracts `issueWeight * decay`, and the Callback issue weight is the multiplier. A Callback photo that never appeared in an earlier weekday issue keeps the full Callback weight.

A Callback issue keeps at most `callbackPickCap` likes, default 4. If a merge leaves more than that, no like is deleted. The taste profile counts only the newest `callbackPickCap` likes as picks.

A Last Call does not count a photo that already appeared in an earlier, non-Last-Call likes file. Re-liking that repeat, skipping it, or tagging it adds nothing to the profile. The earlier issue already recorded that photo. A Last Call photo that never appeared elsewhere counts normally, at weight 1. A Last Call is not a Callback. If both flags are somehow set, the repeat skip still applies, and the weight stays 1.

`shown` lists photos that were in the issue. A photo in `shown` that is not liked is a weak negative signal, not a tagged dislike. The owner may simply have left it alone.

Read likes files. Do not write them.

## Taste profile

The taste profile is derived. The app rebuilds it. Do not edit it.

Files:

- `/Hotline/app/taste-profile.json`
- `/Hotline/app/taste-profile.md`

### When it rebuilds

- After startup sync, without blocking the splash. That rebuild uses the current splash photo, if one is set.
- When **Rebuild taste profile** is pressed in Settings. That rebuild uses the likes copies already on the device. It does not pass the splash photo, so the splash bonus is applied by the startup rebuild.

The rebuild reads every local `*.likes.json` file. It does not download the likes folder again by itself. Startup heals duplicate likes files first, then rebuilds.

Settings shows **Your taste** as the five highest tag ids and scores, not the full profile.

### The formula

These constants are the ones in `lib/likes/taste_profile.dart` and `lib/likes/tag_catalog.dart`.

`issueWeight` is `callbackMultiplier` when the likes file has `callback: true` and is not a Last Call. Otherwise it is 1. The default multiplier is 2. A Last Call always uses weight 1.

Before scoring, the profile collects every photo ID that appears in `shown` or `likes` of any likes file that is not a Last Call. Photo IDs are matched exactly as stored.

For a likes file with `lastCall: true`, a photo ID in that earlier set is skipped. A skipped photo adds nothing: no shown count, no liked weight, no unliked `0.15` penalty, no tag or detail score, no negative score, no model penalty, and no combination. A Last Call photo that is not in that earlier set is scored with the rules below.

`decay(ts)` is 1 when `ts` is 0 or missing. Otherwise:

`ageDays = hours between now and ts, divided by 24`

`decay = 0.5 ^ (ageDays / 90)`

A choice loses half its weight every 90 days. The age uses whole hours, not whole days.

The model name is the second part of the photo ID.

For each photo ID in `shown`:

1. Add `issueWeight` to that model's shown total.
2. If the photo is missing from `likes`, or `liked` is false, subtract `0.15 * issueWeight` from the model's liked total and stop. An unliked shown photo does not add tag scores.
3. If the photo is liked, start with weight `(2 if any positive tag is on, else 1) * issueWeight * decay(photo ts)`.
4. If this photo ID is the splash photo passed into the rebuild, add 3. That 3 is not multiplied by the callback weight or the decay.
5. Add that weight to the model's liked total.
6. For each positive tag that is on, add the weight to that tag's score. For each detail that is on, add the same weight to `tagId/detailId`.
7. If two or more positive tags are on, count that combination once. The combination key is the tag ids sorted and joined with ` + `. Combination counts are plain counts. They are not multiplied by callback, decay, or the tagged weight.

Negative tags are scored from every likes entry, including a photo that is not liked:

- If a negative tag is on, subtract `issueWeight * decay(that tag's ts)` from the tag score.
- If that tag is `neg-face` or `neg-body`, add `0.25 *` that same amount to the model's penalty.
- Each negative detail that is on subtracts the same amount from `tagId/detailId`.

The model score is:

`liked total / shown total - model penalty`

If the shown total is 0, the score is 0 before the penalty. A model that never appears in any `shown` list is left out, even if a likes entry names it.

The profile keeps the 12 combinations with the highest counts.

Blind Pick ratings do not change tag scores or model scores. `blindPicks` records `count`, `average`, and the last 10 ratings, newest first, each with `issue`, `photoId`, `model`, and `rating`.

### How to read the numbers

Higher means a stronger preference. A tag or detail score below 0 is a turnoff: negative tags outweighed positive ones after decay and callback weighting.

A model score around 1 or higher means Ed liked most of what was shown, or liked fewer photos but tagged them, which weighs more. A plain like with no tags adds 1 before decay. A tagged like adds 2. An unliked shown photo subtracts 0.15. `neg-face` and `neg-body` pull the model score down further.

The markdown file rounds every score to 2 decimal places. The JSON keeps the full number.

### Output shape

Using the example likes above as a weekday file would change the callback weight. This example is the profile built at `1798820000000` from that same likes content with `callback` omitted, so the issue weight is 1, and with no splash photo:

```json
{
  "builtAt": 1798820000000,
  "tags": {
    "pose": 2.0,
    "feet": 2.0,
    "bad-lighting": -1.0
  },
  "details": {
    "feet/soles": 2.0
  },
  "models": {
    "Paisley": 0.5666666666666668
  },
  "combos": [
    {
      "tags": "feet + pose",
      "count": 1
    }
  ]
}
```

Why those numbers: the liked photo has positive tags, so its weight is 2. Pose, Feet, and `feet/soles` each get 2. Bad lighting subtracts 1. Three photos were shown. The liked weight is 2, and the two unliked shown photos subtract 0.15 each, so the model score is `(2 - 0.15 - 0.15) / 3 = 0.5666...`. Pose and Feet together count as one combination.

The markdown file for that same profile is:

```markdown
# Taste profile

Built automatically from likes and tags. Do not edit this file.

## Tags
- pose: 2.00
- feet: 2.00
- bad-lighting: -1.00

## Details
- feet/soles: 2.00

## Models
- Paisley: 0.57

## Common combinations
- feet + pose: 1
```

Tags, details, and models are sorted from highest score to lowest. Combinations are sorted from highest count to lowest.

If the same likes file had `callback: true`, the liked weight would be 4, bad lighting would subtract 2, each unliked shown photo would subtract 0.30, and the shown total would be 6. The model score would stay the same in this particular example, because every term doubles. The tag scores would double.

### How a bot should use the profile

Prefer `/Hotline/app/taste-profile.json` and `taste-profile.md` when they exist. They already combine likes, tags, Callback weight, age, and the splash bonus from the last startup rebuild.

If the profile is missing, fall back to the raw `.likes.json` files. Treat `liked: true` as a like. Read tags with the catalog above. Treat an unliked photo in `shown` as a weak signal only.

Never edit the profile, the likes files, or `tags.json` unless the owner asked for a catalog label change, and even then keep every id the same.

## FAQ

**Does a like need tags?**  
No. A plain like is one tap and still counts. Tags are optional. A tagged like counts more in the taste profile.

**Why did a photo become liked when I only picked a tag?**  
A positive tag on an unliked photo also likes it. A negative tag does not.

**Why did the positive tags disappear after an unlike?**  
Unliking clears positive tags. Negative tags stay.

**Why does the `#` button show a count on a photo I have not opened the tray for?**  
The count is the saved tags and details for that photo. Opening the tray is not required for the count to show.

**Can I rename a tag in `tags.json`?**  
Yes, change the label or explainer. Do not change the id.

**What if `tags.json` is missing?**  
The app uses the built-in list. Diagnostics may say `tags.json missing, using built-in defaults`. That is normal.

**Why is a model score not simply likes divided by photos?**  
Tagged likes weigh more, Callback issues weigh more, older likes fade, unliked shown photos subtract a little, and Face or Body negatives subtract a further penalty.

**Who may change these files?**  
The app writes likes files and the taste profile. Helpers and bots read them. They do not write them.

## For bots: do and don't

Do:

- Read `/Hotline/app/taste-profile.json` and `taste-profile.md` first.
- If those files are missing, read `/Hotline/likes/<year>/*.likes.json`.
- Use `/Hotline/app/tags.json` for labels when it exists, otherwise the catalog in this document.
- Treat positive tags as what Ed liked in that photo.
- Treat quality problems as notes about that shot.
- Treat an unliked photo in `shown` as a weak signal.
- Count a Callback issue as double when you reason from raw likes and no profile is available, except an unliked Callback repeat, which adds nothing, and a liked Callback repeat, which adds one extra like at the default multiplier.
- Treat a Callback issue as capped at `callbackPickCap` likes, default 4. If more likes are present, count only the newest ones as picks.
- Read Blind Pick ratings as a check on the profile. Do not fold them into tag or model scores.
- When you reason from raw likes, ignore a Last Call photo ID that also appears in a non-Last-Call likes file. Count a Last Call photo that never appeared elsewhere at weight 1.
- Report a likes file that looks wrong. Do not repair it.

Don't:

- Don't write, upload, merge, rename, or delete a likes file.
- Don't edit `taste-profile.json` or `taste-profile.md`.
- Don't change tag ids.
- Don't treat `bad-lighting`, out-of-focus feet, or cropped feet as a dislike of the model.
- Don't treat a missing like as a negative tag.
- Don't assume the heart opens the tag tray. It does not.
- Don't count a Last Call repeat as a second like, and don't count a skipped Last Call repeat as a pass on that model.
- Don't count an unliked Callback repeat as a pass.
- Don't delete extra Callback likes to enforce the cap.
