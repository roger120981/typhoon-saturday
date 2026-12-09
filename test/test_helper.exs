# Hologram serves the story page from the endpoint. It only starts in the test
# environment when asked to, so compile its bundles and start it here.
{:ok, _apps} = Hologram.Test.setup()

ExUnit.start()
