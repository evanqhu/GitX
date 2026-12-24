sealed class FakeAssistant : HttpMessageHandler
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        if (request.RequestUri?.AbsolutePath != "/v1/chat/completions") throw new Exception("Wrong endpoint");
        return Task.FromResult(new HttpResponseMessage(System.Net.HttpStatusCode.OK)
        {
            Content = new StringContent("""{"status_code":200,"body":{"choices":[{"message":{"content":"feat: example"}}]}}""")
        });
    }
}
