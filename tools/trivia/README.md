# Trivia for the player screen

The Did You Know list starts with facts written ahead of time, title by title, and kept on the server in
`<data_dir>/trivia/` (`movie-<tmdb>.json`, `tv-<tmdb>-<season>-<episode>.json`, `names.json`). Nothing is looked up
while something plays.

1. `wiki_fetch.py` gets the Wikipedia article of each episode or movie (slowly: Wikipedia answers 429 when rushed).
2. `relations.py` asks Wikidata who in the cast is married or related, by TMDB id. READ the result: a wrong link happens
   (an Aubrey Manning on Brooklyn Nine-Nine came back as the zoologist). Marriages that ended are left out.
3. A person or a Claude session writes the facts:
   - in its own words, one or two short sentences, readable from the couch
   - every fact has a `source` that says so: a sentence in the article, or the Wikidata item. No source, no fact
   - never what happens in the plot
   - nothing good to say = no trivia for that one
4. `PUT /api/player-info/<file_id>/trivia` with
   `{"facts": [{"label", "text", "source"}], "first": [tmdb ids to show ahead], "names": {tmdb id: "name they go by"}}`.
