# Selector Animation

When a click either either tab in the selector ("models" or "personas"), the selector should animate to the selected tab, sliding horizontally from one item to the other.
This should occur in the same way on click of one of the tabs or on press of cmd+p to switch to personas if the user is on the models tab and on cmd+k to switch to models if the user is on the personas tab.

Additionally, the items in the list should animate.
If the user is on the models tab and switches to the personas tab, the existing item list should slide horizontally to the left, and the new item list should slide horizontally into view from the right, since the models tab item is on the left and the personas tab item is on the right.
The opposite should occur if the user is on the personas tab and switches to the models tab.
The personas list should slide horizontally to the right out of view, and the models list should slide horizontally into view from the left.
