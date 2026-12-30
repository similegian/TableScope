# Unified Error Component

`UnifiedErrorComponent` (`<app-unified-error>`, in `src/app/shared/unified-error/`) shows a message.

## Inputs

| Input | Type | Default | Purpose |
|---|---|---|---|
| `message` | `string \| null` | `null` | A plain message |
| `severity` | `'error' \| 'warning'` | `'error'` | Visual style |
| `dismissible` | `boolean` | `true` | Whether the user can dismiss it |
| `autoClear` | `boolean` | `false` | Asks to be removed after 5 seconds |

## Behaviour

- `dismissed` is emitted when the user dismisses it and when `autoClear` runs out. The component keeps nothing
  itself, so **the owner has to clear the message**, or it stays.
- Content placed inside the tag appears below the message, for example buttons that act on a warning.

## Example

```html
<app-unified-error
  [message]="errorMessage()"
  (dismissed)="errorMessage.set(null)"
/>
```
