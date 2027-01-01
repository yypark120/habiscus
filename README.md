# Habiscus

An iPhone app for everyday habits and the [75 Hard challenge](https://andyfrisella.com/pages/75hard-info), which is 75 days of the same daily tasks with no days off. It's made for University of Michigan students: it reads the Michigan Dining menus and suggests what to eat at each meal.

There is no account, and nothing you log is uploaded. Your log stays on your phone, apart from the backup copy the install script saves on your own Mac. The app only goes online to download menus from dining.umich.edu. Web links, such as library searches, open in your browser.

## What it does

- **75 Hard:** water, two 45-minute workouts, a food plan, 10 pages of reading and a progress photo. Each of the six tasks has a small garden creature asleep on a hill, and it wakes up when you finish the task. The water goal starts at 64 oz, and you can change it. A missed day sends you back to day 1 unless you change that in Settings.
- **Habits:** add your own, such as skincare or a study block. Choose the name, icon or emoji, type (done or not, count, minutes, checklist), how often, time of day and reminders. You decide whether a missed habit breaks your 75 Hard count.
- **Eat:** pick a dining hall and get plates built from that day's menu, with calories, protein, carbs, fat and fiber per serving. A plate has one or two main dishes, and you can make each meal lighter or heavier. The targets come from the weight, height and goal you type in.
- **Eating out or at home:** take a photo and the app guesses the foods and amounts. If it guesses wrong, type what you're eating, such as "pork dumplings" or "2 eggs, 150 g rice", and it works out the calories again. Typing works without a photo too, and you can search the USDA food list yourself. Guessing runs on your iPhone. It is on to start with, and you can turn it off during setup or in Settings. When it is off, the app doesn't offer it.
- **Move:** the two workouts start out as a morning run and a lifting plan. The plan starts as a beginner full-body routine on Monday, Wednesday and Friday, with easy cardio, stretching or core on the other days. To use your own, type it in, paste it, or take a photo of it. The photo is read on your phone, and you check the result before it's saved. You can also let the app pick a different workout each day in place of a plan.
- **Books:** suggestions based on your interests and how you rate what you read. They come only from the categories you check. You can ask for books like the ones you read, which come from at most three related categories, or for something different, which comes from the categories you checked that are least like those. You can edit or remove any book you've added. Each book has links that search for it at the U-M Library, U-M OverDrive and the Ann Arbor District Library.
- **Journey:** daily snapshots, a photo timelapse and a weight trend.
- **Widgets:** the Home Screen widget shows your day count, today's checklist and one of the six creatures, which blinks, looks around and changes every two hours. The Lock Screen widgets show the day count and your water.

## What you can change

The first time you open the app, a short setup goes through each tab and asks for its main settings. Apart from the 75 days, almost everything can be changed later in Settings:

- **Food:** lose, stay the same or gain, with your own pace. Set how many carbs you want, including keto and net carbs, or type in your own calories and nutrients. You can choose which numbers to show, or hide them all.
- **Diets:** vegetarian, vegan, pescatarian, halal, kosher, gluten free, dairy free, nut free and others. You can also add your own rules and foods to avoid.
- **Workouts:** how long each one lasts, what you do outdoors, which kinds the app can pick, and exercises to leave out.
- **Everything else:** pounds or kilograms, a goal weight, the water goal, up to three quick-add amounts for water, pages, chapters or minutes of reading, a book goal, reminder times, days and wording, and the order of the cards on the Today screen.
- **Creatures:** pick one for the app icon. They move when you tap or drag them, and each has its own kind of sound, such as bubbles, whistles or knocks on wood. Sounds, creature voices and haptics have separate switches.

Diets go by Michigan Dining's own labels, allergen lists and dish names. The app can't check halal or kosher certification or cross-contact, so ask the dining staff if that matters to you. Few dishes are labeled kosher: 15 of 532 dishes on the January 13, 2027 menus of eight halls.

The hill has morning, midday, evening and night light. The sun crosses the sky during the day, the moon and stars come out after sunset, and the app goes dark at night. It works out sunrise and sunset from your phone's clock and time zone, so it never asks for your location. Under **Look and sound** in Settings you can choose light, dark or automatic. Automatic follows the time of day, or your iPhone's setting if you'd rather.

## Health and safety

Habiscus gives general guidelines, not medical advice. 75 Hard is strict: two workouts a day and no days off. The original also asks for a gallon of water a day; the app starts at 64 oz instead. Talk to a doctor first if you have a health condition, take medication, or have had an eating disorder. **Health and safety** in Settings has more, with links to sources. The app won't set a food target below the calories it estimates your body uses at rest, and it won't suggest eating less than you burn if your BMI is under 20.

## Install

You need a Mac with Xcode 27, an iPhone on iOS 26 or later, and a free Apple ID. Photo guesses need iOS 27 and Apple Intelligence, and the option is hidden on phones that can't run them. Everything else works without them.

1. Download this repo with **Code → Download ZIP**, or clone it.
2. In Xcode, open Settings, then Accounts, and add your Apple ID.
3. Copy `Local.example.xcconfig` to `Local.xcconfig` and fill in your Apple team ID, a name for the app that is unique to you (such as `com.yourname.habiscus`) and your iPhone's ID. The comments in that file say where to find them.
4. Plug in your iPhone. Turn on Developer Mode in Settings, under Privacy & Security, and let the phone restart.
5. In Terminal, go to the repo folder and run `./install.sh`.
6. The first time, trust your Apple ID on the phone in Settings, under General, then VPN & Device Management.

Apps signed with a free Apple ID stop opening after 7 days. Plug the phone in and run `./install.sh` again every 6 days. It updates the app in place, and copies your log to `backups/` on your Mac first.

## Photo guess accuracy

I tested it on 30 weighed cafeteria plates that I had not used to adjust its portion sizes. The guess was off by 122 calories on average, and 13 of the 30 were within 25%. The worst misses were more than 400 calories, on dense or oily food. Those plates were small, averaging 363 calories, so expect large restaurant meals to come out too low. Check the amounts before you save.

## For developers

- `swift test` runs the rules for days, habits, food, workouts and books on a Mac.
- `Habiscus/Core` holds the rules, `Habiscus/App` holds the screens and `HabiscusWidgets` holds the widgets. The app writes the numbers the widgets show to a small file on the phone, and the widgets read it from there.
- `tools/render_art.sh` redraws the creatures, the hill and the icons. You only need it if you change the art.
- If the Eat tab says it couldn't read the page, the dining site has probably changed. `Habiscus/Core/DiningScript.swift` is the part that reads it.
- `Habiscus/personal.json` is optional. It sets starting values for a fresh install, using the field names of `AppSettings` in `Habiscus/Core/Models.swift`. Git ignores it, along with `Local.xcconfig` and `backups/`. `./install.sh` includes it in the copy it puts on your phone. A Release build made in Xcode leaves it out.

## Credits

- Food data: USDA FNDDS 2021–2023, public domain.
- Photo guess portion sizes and accuracy test: [Nutrition5k](https://github.com/google-research-datasets/Nutrition5k), CC BY 4.0. None of its photos are in this repo.
- Menus: Michigan Dining.

This project is not affiliated with the University of Michigan, Michigan Dining or 75 Hard.

## License

[MIT](LICENSE)

The title font is [Grandstander](https://github.com/Etcetera-Type-Co/Grandstander), under the [SIL Open Font License](Habiscus/Fonts/Grandstander-OFL.txt).
