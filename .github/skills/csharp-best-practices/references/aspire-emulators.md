# Illustration: Aspire emulator setup

This example illustrates **Expose the contract, not implementation details**.
The methods below are application-defined extensions, not Aspire SDK APIs.

## Before

```csharp
var worker = builder.AddProject<Projects.Worker>("worker");
if (useLocalEmulators)
{
    worker.WithLocalQueue().WithLocalBlobStorage();
}
else
{
    worker.WithEnvironment("ConnectionStrings__uploads", "");
}
```

## After

```csharp
var worker = builder.AddProject<Projects.Worker>("worker");
worker.WithQueue().WithBlobStorage();
```

Each method checks the same side-effect-free local-emulator predicate.
`WithQueue()` wires the queue locally and does nothing otherwise.
`WithBlobStorage()` wires Azurite locally and explicitly clears the worker's
`uploads` connection string otherwise, preventing inherited storage access.

Review each call independently: removing the queue call must not change the
storage fallback; removing the storage call must leave the `uploads` setting
untouched.
