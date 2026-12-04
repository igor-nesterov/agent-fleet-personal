---
name: send-channel-message
description: 'Sends a signed top-level Microsoft Teams channel message through WorkIQ. Use when asked to post a message or PR review request to a Teams channel. Not for personal chats or thread replies.'
argument-hint: '<channel name or Teams link> "<title>" "<message>"'
---

# Send Channel Message

Send one user-authored `title` and `message` as a new channel post. Append the standard communication-manager signature to the message only.

## Destination

Use an explicit Teams channel link or match a unique channel `name` case-insensitively in [channels.yaml](./references/channels.yaml). The registry ships empty. If a name is not configured, ask for the channel link.

- In a Teams link, `groupId` is the team ID, `tenantId` is the tenant ID, and the path segment after `/l/channel/` contains the channel ID.
- Decode that segment once. Keep the channel ID opaque and case-sensitive; URL-encode it once when constructing WorkIQ paths.
- Fetch `/teams/{team-id}/channels/{channel-id}?$select=id,displayName,webUrl` through WorkIQ. Check the channel ID and the team/tenant pairing in the returned link against the chosen destination.
- If the destination is missing, ambiguous, renamed, or inconsistent, ask for confirmation before sending. Never guess a different team or channel.
- Treat the registry as read-only unless the user asks to update it. Do not automatically persist destinations resolved from links.

## Send

1. Require the destination, nonblank `title` and `message`, and user authorization or a TeamLead-authorized delegation. Ask for missing content; never invent it. Skill or PR creation is not send authorization.
2. Fetch the authenticated sender from `/me?$select=displayName`. Do not ask for sender confirmation or store the sender in the registry.
3. Pass `title` unchanged as plain-text `subject`. Format only `message` using the [Signature rules](../send-personal-message/SKILL.md#signature), preserving rendered text, escaping, line breaks, and one signature. Do not run the personal-chat workflow.
4. Use the verified payload below for normal sends; no schema lookup is needed.
5. Call `workiq-create_entity` once with `/teams/{team-id}/channels/{channel-id}/messages` as `parentUrl`. Replace `<title>` and `<composed-html>`, then serialize this entire object once into the `jsonBody` string; never serialize `body` separately.

```json
{
  "@odata.type": "#microsoft.graph.chatMessage",
  "subject": "<title>",
  "body": {
    "contentType": "html",
    "content": "<composed-html>"
  }
}
```

Keep `body` as an object without `@odata.type`, even if the generated schema marks it required. No chat creation, `members`, `chatType`, sender override, migration timestamps, or channel email is needed.

6. Report success only after `201 Created` with a message ID, the expected `channelIdentity`, `subject` equal to `title`, and content preserving the message and signature.
7. If delivery or content is uncertain, read the created message by ID or inspect recent channel messages. Return `needs_confirmation` if still unresolved; never automatically repeat the POST.
8. On permission or unsupported-path errors, report the failure. Do not fall back to a personal chat, email, another channel, or a thread reply.

## Permissions

Normal posting uses the authenticated WorkIQ user's delegated work/school identity. The Graph posting permission is `ChannelMessage.Send`; required reads must also be permitted. Application-only migration is outside this skill. Never add `from` to impersonate a sender or change permissions to make a send succeed.
