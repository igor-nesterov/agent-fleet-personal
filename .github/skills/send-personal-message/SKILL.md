---
name: send-personal-message
description: 'Send a personal one-to-one Microsoft Teams message through WorkIQ. Use when asked to message, DM, ping, or text a person in Teams.'
argument-hint: '<recipient> "<message>"'
---

# Send Personal Message

Send one exact user-authored message, followed by the standard communication-manager signature, to one person in a Teams personal chat.

## Signature

Compose every outgoing message as HTML so Teams preserves the visual separation between the user-authored message and this quoted signature:

```html
<p>{{escaped-message}}</p><blockquote><emoji alt="🤖"></emoji> <strong>Agents Fleet | AI Communication Manager</strong> <emoji alt="🌀"></emoji><br>Sent on behalf of <strong>{{escaped-sender-display-name}}</strong></blockquote>
```

- HTML-escape the user-authored message and sender display name before inserting them. At minimum, escape `&`, `<`, `>`, `"`, and `'`.
- Replace every line break in the escaped user-authored message with `<br>` so its rendered text remains unchanged.
- Replace `{{escaped-sender-display-name}}` with the authenticated WorkIQ user's escaped `displayName`.
- Append the `<blockquote>` signature exactly once. Do not add a second signature if the user-authored message already ends with the same rendered signature.
- Do not add, remove, or rewrite any other user-authored content.

## Contact Registry

The optional [contact registry](./references/contacts.yaml) ships empty. If configured, match the recipient case-insensitively against `name`, `aliases`, `email`, and `teams_upn`.

- Treat the registry as read-only unless the user asks to update it.
- An exact, unique `name`, `email`, or `teams_upn` match may proceed directly.
- An `aliases` match is provisional. Show the resolved `name` and `teams_upn`, ask whether it is the correct person, and wait for confirmation.
- Do not send after an alias match unless the user confirms it.
- Validate the stored `entra_object_id` with WorkIQ before sending.
- If no entry matches, resolve the person through WorkIQ and require one unique directory result. Do not persist it automatically.
- Ask the user when the recipient is missing, ambiguous, or matched by alias.

## Send

1. Preserve the rendered user-authored message exactly, including case, punctuation, and line breaks. Compose the outgoing HTML according to the Signature rules above; do not add any other text.
2. Treat a request containing both recipient and message as authorization to send, except an alias match still requires identity confirmation.
3. Use the authenticated WorkIQ user as the sender. Fetch the sender from `/me?$select=id,displayName,userPrincipalName,mail`; do not ask for sender confirmation or store the sender in the contact registry.
4. Fetch the recipient by Entra object ID. If a stored ID is stale, resolve `teams_upn` and verify the result.
5. Get the WorkIQ create schemas for `/chats` and `/chats/{chat-id}/messages` when not already known.
6. Create or retrieve the one-to-one chat by posting to `/chats`:

```json
{
  "chatType": "oneOnOne",
  "members": [
    {
      "@odata.type": "#microsoft.graph.aadUserConversationMember",
      "roles": ["owner"],
      "user@odata.bind": "https://graph.microsoft.com/v1.0/users('<sender-id>')"
    },
    {
      "@odata.type": "#microsoft.graph.aadUserConversationMember",
      "roles": ["owner"],
      "user@odata.bind": "https://graph.microsoft.com/v1.0/users('<recipient-id>')"
    }
  ]
}
```

7. Post once to `/chats/<chat-id>/messages`:

```json
{
  "body": {
    "contentType": "html",
    "content": "<composed-html>"
  }
}
```

8. Report success only when WorkIQ returns `201` and the response body matches the composed HTML. If the result is uncertain, inspect the chat before retrying to avoid duplicates.
