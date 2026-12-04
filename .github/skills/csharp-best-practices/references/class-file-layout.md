# Illustration: one file per top-level class

This case illustrates **Give each top-level class its own file**.

## Before: three classes in `TextFormatters.cs`

```csharp
namespace Example.Formatting;

internal abstract class TextFormatterBase
{
    public string Format(string text) => FormatCore(text.Trim());

    protected abstract string FormatCore(string text);
}

internal sealed class UppercaseFormatter : TextFormatterBase
{
    protected override string FormatCore(string text) => text.ToUpperInvariant();
}

internal sealed class LowercaseFormatter : TextFormatterBase
{
    protected override string FormatCore(string text) => text.ToLowerInvariant();
}
```

## After: one class per file in the same folder

First check where this feature keeps its formatters. If it already has a
`Formatters` folder, use it. If no folder serves that role, create
`Formatting`, as shown below. The namespace and class bodies stay the same.

`Formatting/TextFormatterBase.cs`

```csharp
namespace Example.Formatting;

internal abstract class TextFormatterBase
{
    public string Format(string text) => FormatCore(text.Trim());

    protected abstract string FormatCore(string text);
}
```

`Formatting/UppercaseFormatter.cs`

```csharp
namespace Example.Formatting;

internal sealed class UppercaseFormatter : TextFormatterBase
{
    protected override string FormatCore(string text) => text.ToUpperInvariant();
}
```

`Formatting/LowercaseFormatter.cs`

```csharp
namespace Example.Formatting;

internal sealed class LowercaseFormatter : TextFormatterBase
{
    protected override string FormatCore(string text) => text.ToLowerInvariant();
}
```

## Rationale and trade-off

Two extra files let a reader find either formatter by name. The `Base`
suffix identifies where the shared trimming behavior lives; a change to
uppercase conversion belongs in `UppercaseFormatter.cs` alone.

## Behavioral review check

Call `Format("  AbC  ")` on each formatter before and after the split.
The uppercase formatter must return `"ABC"` and the lowercase formatter
`"abc"` in both layouts.
