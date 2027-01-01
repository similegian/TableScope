/* Loads the schema in the file of -param. Prints only errors */
CREATE ALIAS DICTDB FOR DATABASE VALUE(LDBNAME(1)).
RUN prodict/load_df.p (SESSION:PARAMETER).
QUIT.
