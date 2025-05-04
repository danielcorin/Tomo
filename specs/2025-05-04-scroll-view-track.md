# Make scroll view track color transparent

The `ScrollView` in @ChatView has the default scroll track color.
This UI results in a poor looking UI as the scroll track closely borders the top of the @ChatViewInput after the are enough messages in the @ChatView that the scrollbar appears.

The goal is to modify the @ChatView so that the scroll track is transparent so only the scrollbar is visible when it appears.
This is not supported by the `ScrollView` component, so we need to use a custom component.
