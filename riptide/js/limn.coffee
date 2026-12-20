# noop.pw/limn: a YouTube embed loads only when it is asked for (a click); until then it is a link, and nothing is
# fetched from YouTube

for a in document.querySelectorAll 'a.yt-embed[data-list]'
  do (a) ->
    a.addEventListener 'click', (e) ->
      e.preventDefault()
      f = document.createElement 'iframe'
      f.className = 'yt-embed'
      f.src = "https://www.youtube-nocookie.com/embed/videoseries?list=#{a.dataset.list}&autoplay=1"
      f.title = 'limn on YouTube'
      f.allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen'
      f.allowFullscreen = true
      a.replaceWith f
