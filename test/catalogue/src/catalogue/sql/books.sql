-- name: AddBook :exec
insert into books (title, pages) values (?, ?);

-- name: BookByTitle :one
select id, title, pages from books where title = ?;
