# Hotline 1.1 test checklist

Run this on the Samsung S24 Ultra and on the Windows 11 PC after installing v1.1.5.

1. Settings shows `v1.1.5 (build 34)`.
2. A liked heart is pink `#F96EA2` on the cover, on the photo, and in the enlarged viewer.
3. Open a weekday issue and a Callback issue. Like a photo with one tap. The heart does not open the tag tray.
4. In the enlarged view, the button next to the heart shows `#` at the button's size, without a first-frame jump. Open a photo that already has tags, including a count of 10 or more if you have one. Before pressing `#`, the count is a small number beside `#`, not a second large character. Press `#`. The tray opens and stays open. Press it again and the tray closes.
5. Open the tray. Every chip, including Not quite, is visible or reachable on the phone. Pick Pose and Feet. Feet opens Soles, Toes, and Arches. Selected positive chips fill `#68FFA9` with dark text. The `#` button shows the small count.
6. Tap Feet again. The tag and its details clear.
7. Tap **Not quite**. Negative chips use `#FF6D35`. Add Bad lighting on a photo you did not like. The photo stays unliked, the chip fills orange, and the enlarged view stays open.
8. With the tray open, swipe to the next photo. The tray stays open and shows that photo's tags. The side arrows still change photos. Tag a few photos. Each tag stays on the photo you tagged.
9. Close the enlarged view and open another photo. Press `#` and pick a chip. The chip responds, and the enlarged view stays open.
10. On an unliked photo, open the tray and pick Pose. The photo becomes liked.
11. Unlike a tagged photo. Positive tags disappear. A negative tag on that photo stays.
12. Like and tag on the phone, then wait up to a minute or bring the PC app back to the front without leaving the issue. The tags appear. Do the reverse.
13. Turn the phone offline, tag a photo, then reconnect. The tag is still there after the app uploads.
14. In Settings, tap **Rebuild taste profile**. **Your taste** shows a short summary. On MEGA, `/Hotline/app/taste-profile.json` and `taste-profile.md` exist.
15. If you uploaded `/Hotline/app/tags.json` with a changed label, the tray shows the new label after the next sync.
16. An older likes file from 1.0 still shows its hearts.
17. Reopen a Callback issue. A photo that still has positive tags shows as liked.
