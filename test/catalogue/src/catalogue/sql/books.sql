-- name: AddBook :exec
insert into books (title, pages, in_print) values (?, ?, ?);

-- name: BookByTitle :one
select id, title, pages, in_print from books where title = ?;
