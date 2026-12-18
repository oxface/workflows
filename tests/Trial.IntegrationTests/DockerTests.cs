using System.Diagnostics;

namespace Trial.IntegrationTests;

public sealed class DockerTests
{
    [Fact]
    public async Task RunsAContainerOnDocker()
    {
        Assert.Equal("docker", Environment.GetEnvironmentVariable("ASPIRE_CONTAINER_RUNTIME") ?? "docker");

        using var docker = Process.Start(
            new ProcessStartInfo("docker", ["run", "--rm", "alpine:3", "echo", "from-a-container"])
            {
                RedirectStandardOutput = true,
            }
        )!;
        var output = await docker.StandardOutput.ReadToEndAsync(TestContext.Current.CancellationToken);
        await docker.WaitForExitAsync(TestContext.Current.CancellationToken);

        Assert.Equal(0, docker.ExitCode);
        Assert.Equal("from-a-container", output.Trim());
    }
}
