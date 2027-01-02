# Battle Autopilot 0.16.0 (test build)

Red, Blue, Yellow, Gold, Silver, Crystal, FireRed, LeafGreen, Ruby, Sapphire, Emerald,
HeartGold, SoulSilver, Black and White.

- **Battle computer:** plays wild and trainer battles. It looks several
  turns ahead with the game's own rules and picks moves, switches and who comes
  in after a knockout. When several choices win about as surely, the best type
  matchup decides.
- **Double battles:** it looks ahead for both of your Pokemon together: who hits whom, when to
  switch, and what not to do to the one beside it. Also beside a partner, and in the triple
  and rotation battles of Black and White.
- **Hands-off:** in AUTO nothing has to be pressed from the encounter until you
  are back outside. That covers all text, level-ups, evolutions, new moves,
  nicknames (always no), the trainer's words before the battle, double and larger
  battles, the Safari Zone, and the way back after a blackout.
- **Catching:** by default for a living dex, plus any shiny. It weakens the target safely, uses sleep or paralysis, then throws balls.

- **Switch training:** your weakest Pokemon starts the battle, leaves for a strong
  one, and both get half the experience. Off until you turn it on.

- **Hunt:** press G and it runs back and forth in grass, in a cave or on the water, or fishes,
  battle after battle, for levels, catches or rare Pokemon.

- **Battle Frontier:** in Emerald, press G in any of its seven facilities and it plays round after round.

- **Healing items:** Potions and cures from your bag, in trainer battles, when that wins
  more often than any move or switch. Off until you turn it on, because they are used up.

It knows the opponent's full team, but never the dice to come.

It attacks unless a stat or status move is clearly better, and each turn spent without an
attack on the same opponent raises that bar, so it does not repeat Leer or Growl for ever.

**Back up your save before the first try.** Tested in the real FireRed, Emerald, Red, Blue and
Yellow. LeafGreen, Ruby, Sapphire, Gold, Silver, Crystal, HeartGold, SoulSilver, Black and White
were tested with made-up data only.

## Settings (START > MODS in the game, or MODS in the launcher)

- **MODE**: starts on ADVISE, which only shows its choice at the top left.
  AUTO plays for you. OFF does nothing.
- **BATTLE COMPUTER**: ALL BATTLES, TRAINERS ONLY or OFF.
- **HEALING ITEMS**: OFF, BIG BATTLES (Gym leaders, rivals, the League) or ALL TRAINERS.
- **SWITCH TRAINING**: OFF, WILD ONLY, or WILD + TRAINERS.
- **TRAIN UP TO: LEVELS BELOW**: 5. Training stops this many levels below your
  strongest Pokemon.
- **WEAKEN FIRST**: on. Uses attacks, sleep or paralysis until the catch chance
  reaches GOOD ENOUGH CHANCE.
- **NEW MOVES**: UPGRADES ONLY, KEEP OLD MOVES or ASK ME.
- **CATCH**: LIVING DEX, UNCAUGHT + SHINY, UNCAUGHT or OFF.
- **BALL RESERVE** (5), **GOOD ENOUGH CHANCE** (50%, up to 90%),
  **MOST BALLS PER TARGET** (15), **USE SPECIAL BALLS** (off: Premier and Luxury Balls,
  and the balls Kurt makes).

It throws the cheapest ball with at least the good-enough chance. If none has it,
it throws the cheapest with 25%, or else the one most likely to work. It never
throws a Master Ball.

Against ordinary wild Pokemon it attacks if the risk of knocking the target out is
10% or less, so a rare critical hit can still do it. Shiny and one-time Pokemon are
attacked only if they would survive even that. When it throws without weakening
below your chosen chance, the line at the top left says why.

The whole party counts. If somebody on the bench can weaken the target safely, or put it to
sleep or paralyze it, clearly better than the one that is out, that one comes in first. It has
to be worth the free turn this gives the target, and a Pokemon that the target could knock out
or hurt badly on the way in stays out. At most two such switches in one battle.

A Pokemon that may leave after its turn, such as Abra with Teleport, gets the best ball at
once instead of being weakened.

### Hunt

Set MODE to AUTO and BATTLE COMPUTER to ALL BATTLES, then press **G**:

- in tall grass or in a cave: it runs back and forth there, and stays on ground with wild Pokemon.
- while surfing: the same on the water.
- facing water with a rod: it fishes again and again.

It holds B to run. Red, Blue, Yellow, Gold, Silver and Crystal have no running, so it gets on
your Bicycle if you have one, and walks if not. FireRed needs the Running Shoes.

- **HUNT WITH G KEY**: LEVELS + CATCHES fights everything and catches what CATCH asks for.
  RARE ONLY runs from Pokemon you don't need, still catches those you do, and stops
  after catching a rare one: shiny, one-time, or 5% or less of what lives there or of what the rod brings.
- **HUNT STARTS WITH**: G KEY, or G OR STANDING STILL (three seconds, for a controller).
- **HUNT: ROD**: BEST, GOOD ROD or OLD ROD.
- **HUNT: STOP WHEN COMPLETE**: off. When on, it stops once you have everything CATCH wants
  from the spot: all that lives in this grass, cave or water, or all that this rod brings here.
  With LIVING DEX that includes the extras for evolutions. The line at the top left lists what
  is still needed. RARE ONLY then goes on after a rare catch, until all is caught or a
  shiny is. In Gold, Silver, Crystal, HeartGold and SoulSilver it goes by who is around at this
  time of day, in Black and White by the season. Each rod counts by itself. Feebas spots, swarms in Ruby,
  Sapphire and Emerald, and Johto's Safari Zone in HeartGold and SoulSilver are not counted.
- **HUNT: STOP AT LEVEL**: 0 is no level. With SWITCH TRAINING it waits for everybody.
- **HUNT: STOP UNDER HP %**: 40, of your strongest Pokemon or the whole team.

It also stops when you press any button, when somebody faints, when your strongest is almost
out of PP, when a battle is left to you, after 400 steps without a battle (a Repel?) and
after 40 casts without a bite. The line at the top left says why. It does not heal or walk
to a Pokemon Center.

### Battle Frontier

Emerald. Set MODE to AUTO and BATTLE COMPUTER to ALL BATTLES, stand in the lobby of a facility
and press **G**. It signs up at the nearest counter (single, double or multi battles), picks the
team, answers the questions, walks, battles, and signs up again. G or any other button stops it. Press
G again to go on, also in the middle of a round.

- **FRONTIER: PLAY UNTIL**: A LOSS, ONE ROUND IS OVER, or I STOP IT, which signs up again after a loss.
- **FRONTIER: LEVEL**: LEVEL 50 or OPEN LEVEL.
- **The team**: the first Pokemon of your party that may enter together, so put your best ones
  first. They need different species and different held items. In the Battle Dome it sends the two of the three
  that do best against the next opponent.
- **Battle Factory**: it rents the three that do best against the next opponent, and swaps after a
  win when that clearly helps.
- **Battle Pike**: it goes by the hint about one of the three curtains.
- **Battle Pyramid**: it knows where the exit is, stays out of the trainers' sight where it can,
  takes items that lie near the way, and heals with them. Your Pokemon may not hold anything there.
- **Battle Tower, multi battles**: it takes the partner whose Pokemon fit yours best.

The game saves by itself before each round, as it always does there. It never records
a battle over an old recording. Link battles are left to you.

### Living dex

It counts your party and boxes (not the day care). Of each species it wants one to
keep, plus one for every later evolution that is not in the wild in the same game.
In FireRed that means one Pidgey, two Pidgeotto and four Eevee. Evolutions by trade count, because the
one to trade has to be caught anyway. FireRed and LeafGreen block evolutions past
Mew until you have the National Dex, so extras for those start after that.

One-time Pokemon such as legendaries are caught automatically: sleep first, no
ball limit, and the reserve may be used. Save before you meet one.
If your team is losing to one, the mod keeps throwing balls and does not run. With no balls left it hands the battle to you.

Press a direction in the short pause before a move or throw to play the rest of that
battle yourself.

## Red, Blue and Yellow

- Open the settings with F10 or from the launcher.
- An EXP.ALL in the bag cuts a trainee's share to about 29%. Keep it in the PC
  while you train.
- A catch needs room in the party or in the box that is in use now, not just in any box.
- Few balls reach 50% there: a Poke Ball tops out near 18% on a Pokemon like
  Squirtle. The line at the top left says so.
- A ghost in the Tower is run from until you have the Silph Scope.

## Gold, Silver and Crystal

- Open the settings with START > MODS.
- A catch needs room in the party or in the box that is in use now.
- Pokemon that like to flee are put to sleep first if you can. Roaming ones such
  as Raikou get the best ball at once.
- The Bug-Catching Contest is yours to play.

## HeartGold and SoulSilver

- A ball can't be aimed at a Pokemon that is up in the air, underground or behind a
  substitute. It breaks the substitute, or uses the move that does the least, and
  throws on the next turn.
- Net, Nest, Repeat, Timer, Quick, Dusk, Dive and Heal Balls are used when they are
  the best choice. Kurt's balls, Luxury and Premier Balls only with USE SPECIAL BALLS.
- Roaming Pokemon get the best ball at once.
- For the living dex, swarms, headbutted trees, radio sounds and the Safari Zone count as
  the wild. Evolutions that can't happen in Johto or Kanto, such as Leafeon, are left out.
- The Bug-Catching Contest and the Battle Frontier of these two games are yours to play.

## Black and White

- Two against two, three against three and rotation battles are played one turn at a
  time. In a triple battle a Pokemon that can reach nobody moves to the middle.
- When one of a wild pair has fainted, the other one is caught if it is wanted.
- A ball can't be aimed at a Pokemon that is up in the air or underground, so it waits
  a turn with the move that does the least.
- Roaming Pokemon get the best ball at once.
- For the living dex, every season, shaking grass, dark grass, rippling water and outbreaks
  count as the wild. Evolutions by magnetic field, mossy or icy rock are left out, because
  this version of the game does not have them.
- The Battle Subway and similar places, and the Entree Forest, are yours to play.

## Healing items

- Used on the Pokemon that is out, in single trainer battles only. Never in wild battles.
- It uses Potions of every size, the drinks, Full Restores and the cures for one or all
  ailments. It leaves Revives, Ethers, X items, berries and the bitter herbs alone.
- It takes the smallest Potion that fills most of what is missing, and the cure for just
  that ailment before a Full Heal.
- An item has to win at least 4 in 100 battles more than the best move or switch, and it uses
  five at most in one battle.

## Switch training

The lowest level with at least half its HP starts the battle. Only the battle uses
that order, so your party stays as you arranged it. Each plan is played out 40
times before it is used.

- If the trainee can win alone with half its HP left, it does, and earns everything.
- Otherwise it leaves on turn one for a Pokemon that should win with at least 35%
  of its HP left. The trainee is not sent in again against that foe.
- If nobody can do that safely, it leaves the battle. If the trainee is too slow
  to be sure of getting away, a sturdy Pokemon covers it first.
- After three such battles in a row it just plays to win until your team has been healed.
- Trainer battles need WILD + TRAINERS. If nobody is trained in one, the line on screen
  says why: the setting, a big battle, weak ones under half HP, or nobody weak enough.
- A Pokemon far below your strongest (5 levels, less in a young team), or one that can't
  hurt the foe, is brought in only for a clear gain, and is taken out again before a hit
  that could take it down, while a strong one is left.
- Whoever covers the trainee has at least a quarter of its HP and an attack that works.
- Against trainers it uses the free switch after each knockout, so the trainee is
  paid for every foe. This needs the SHIFT battle style.
- Gym leaders, rivals, the leaders of the villain teams, the Battle Frontier's bosses
  and the League are played to win.
- A wild Pokemon you want to catch is caught, not trained on: catching pays no
  experience, so your usual first Pokemon starts.

A trainee holding the Exp. Share gets three quarters.

## New moves

With four moves known, UPGRADES ONLY swaps a weaker attack for a clearly stronger
one of the same type, such as Bubble for Water Gun. It never gives up a move from a
TM or HM, or a quick attack. Anything else keeps the four old moves.

SWITCH TRAINING plays its battles even if BATTLE COMPUTER is OFF.

## When it leaves the battle to you

A shiny or one-time Pokemon it can't catch (no balls, no room), the Battle Frontier
of HeartGold and SoulSilver, the Battle Subway, the Entree Forest, link battles, the Bug-Catching Contest, catching lessons, and anything it does not expect. It runs from ghosts
and from wild battles it expects to lose. Double and larger battles are played
without healing items and without switch training, and the Safari Zone with balls only.

A target can still end the battle itself, with Self-Destruct, recoil or Roar.

## Tests

`GAME_DIR=<gen1recomp source> sh tests/run.sh` (needs luajit). No cartridge file.
Set `GAME=red` (or blue, yellow, gold, silver, crystal, emerald, ruby, sapphire, heartgold, soulsilver, black, white) to run them as that game.
