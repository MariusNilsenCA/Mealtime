# Mealtime

A WoW Forever addon that shows drinking and eating on your player cast bar.

- **Drinking:** the cast bar fills blue and runs down like a channeled spell, with the drink's name.
  Your mana shows under it ("Full mana" when you are full).
- **Eating:** the same in green, with your health.
- **Both at once:** the one with the shortest time left sits in front and comes first in the text; the other sits behind it, and each runs down on its own.
  Where the two bars overlap, the bar is teal. The text says "Drink & Food", with your mana and
  health under it.
- A real spell cast always shows over Mealtime.

## Notes

- Mealtime does not change Blizzard's cast bar, so it causes no taint ("blocked") errors. It lays its
  own bar over the cast bar, in the same place, with the same art, and it follows the cast bar when
  you move it in Edit Mode.
- It finds buffs named "Drink", "Food", "Food & Drink" and "Refreshment" (English client).
- It works with the Gamepad UI. The bar takes no controller or mouse input.

## Commands

- `/mealtime` shows a 10-second test drink.
- `/mealtime both` shows a test of drinking and eating at once.
- `/mealtime info` shows which cast bar Mealtime follows.
