# New Conversation while Streaming

When we submit a message, a response eventually begins streaming from the server.

If the "new chat" menu item or the "new chat" hotkey is used while a message is being streamed, currently this causes a crash.

The correct behavior is that when we cancel the response, we should use the same mechanism as the "Stop Streaming" button to first cancel the response, then clear the messages and start a new conversation.
