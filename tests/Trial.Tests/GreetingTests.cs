namespace Trial.Tests;

public sealed class GreetingTests
{
    [Fact]
    public void GreetsByName() => Assert.Equal("Hello, CI.", Greeting.For("CI"));
}
