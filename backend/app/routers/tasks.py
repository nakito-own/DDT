from fastapi import APIRouter, Depends, HTTPException, status

from app.dependencies import get_current_session
from app.schemas.task_access import (
    AcceptTaskInviteRequest,
    GrantTaskAccessRequest,
    SharedTaskQueueResponse,
    TaskAccessSettingsResponse,
    TaskAccessUser,
)
from app.schemas.task import (
    CreateTaskCommentRequest,
    CreateTaskRequest,
    TaskCommentResponse,
    TaskResponse,
    UpdateTaskRequest,
    UpdateTaskStatusRequest,
)
from app.services.session_service import SessionContext
from app.services.task_access_service import task_access_service
from app.schemas.queue import QueueSettingsResponse, QueueSettingsWrite
from app.services.queue_service import QueueSettingsError, queue_service
from app.services.task_service import (
    TaskNotFoundError,
    TaskRelationError,
    task_not_found,
    task_relation_error,
    task_service,
)

router = APIRouter()


@router.get("", response_model=list[TaskResponse])
def list_tasks(context: SessionContext = Depends(get_current_session)):
    return task_service.list_tasks(context.user_id)


@router.get("/deleted", response_model=list[TaskResponse])
def list_deleted_tasks(context: SessionContext = Depends(get_current_session)):
    return task_service.list_deleted_tasks(context.user_id)


@router.get("/archived", response_model=list[TaskResponse])
def list_archived_tasks(context: SessionContext = Depends(get_current_session)):
    return task_service.list_archived_tasks(context.user_id)


@router.get("/queue-settings", response_model=QueueSettingsResponse)
def get_personal_queue_settings(
    context: SessionContext = Depends(get_current_session),
):
    return queue_service.get_personal(context.user_id)


@router.put("/queue-settings", response_model=QueueSettingsResponse)
def save_personal_queue_settings(
    payload: QueueSettingsWrite,
    context: SessionContext = Depends(get_current_session),
):
    try:
        return queue_service.save_personal(context.user_id, payload)
    except QueueSettingsError as exc:
        raise task_relation_error(exc) from exc


@router.get("/access", response_model=TaskAccessSettingsResponse)
def get_task_access(context: SessionContext = Depends(get_current_session)):
    return task_access_service.settings(context.user_id)


@router.post("/access", response_model=TaskAccessUser, status_code=201)
def grant_task_access(
    payload: GrantTaskAccessRequest,
    context: SessionContext = Depends(get_current_session),
):
    return task_access_service.grant(context.user_id, payload.user_id)


@router.post("/access/invite/accept", response_model=SharedTaskQueueResponse)
def accept_task_invite(
    payload: AcceptTaskInviteRequest,
    context: SessionContext = Depends(get_current_session),
):
    return task_access_service.accept_invite(payload.token, context.user_id)


@router.delete("/access/{user_id}", status_code=204)
def revoke_task_access(
    user_id: int,
    context: SessionContext = Depends(get_current_session),
):
    task_access_service.revoke(context.user_id, user_id)


@router.get("/shared", response_model=list[SharedTaskQueueResponse])
def list_shared_task_queues(context: SessionContext = Depends(get_current_session)):
    return task_access_service.list_shared_queues(context.user_id)


def _shared_owner(owner_id: int, viewer_id: int) -> None:
    task_access_service.require_view(owner_id, viewer_id)
    if owner_id == viewer_id:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Задачи не найдены",
        )


@router.get("/shared/{owner_id}", response_model=list[TaskResponse])
def list_shared_tasks(
    owner_id: int,
    context: SessionContext = Depends(get_current_session),
):
    _shared_owner(owner_id, context.user_id)
    return task_service.list_tasks(owner_id)


@router.get("/shared/{owner_id}/archived", response_model=list[TaskResponse])
def list_shared_archived_tasks(
    owner_id: int,
    context: SessionContext = Depends(get_current_session),
):
    _shared_owner(owner_id, context.user_id)
    return task_service.list_archived_tasks(owner_id)


@router.get("/shared/{owner_id}/queue-settings", response_model=QueueSettingsResponse)
def get_shared_queue_settings(
    owner_id: int,
    context: SessionContext = Depends(get_current_session),
):
    _shared_owner(owner_id, context.user_id)
    return queue_service.get_personal(owner_id)


@router.post("", response_model=TaskResponse, status_code=201)
def create_task(
    payload: CreateTaskRequest,
    context: SessionContext = Depends(get_current_session),
):
    try:
        return task_service.create_task(
            owner_id=context.user_id,
            author_id=context.user_id,
            payload=payload,
            username=context.username,
        )
    except TaskRelationError as exc:
        raise task_relation_error(exc) from exc
    except TaskNotFoundError as exc:
        raise task_not_found() from exc


@router.get("/{task_ref}", response_model=TaskResponse)
def get_task(
    task_ref: str,
    context: SessionContext = Depends(get_current_session),
):
    try:
        return task_service.get_task_by_ref(task_ref, context.user_id)
    except TaskNotFoundError as exc:
        raise task_not_found() from exc


@router.post(
    "/{task_ref}/comments",
    response_model=TaskCommentResponse,
    status_code=201,
)
def add_task_comment(
    task_ref: str,
    payload: CreateTaskCommentRequest,
    context: SessionContext = Depends(get_current_session),
):
    try:
        return task_service.add_comment_by_ref(
            task_ref=task_ref,
            user_id=context.user_id,
            text=payload.text,
        )
    except TaskNotFoundError as exc:
        raise task_not_found() from exc


@router.put("/{task_ref}", response_model=TaskResponse)
def update_task(
    task_ref: str,
    payload: UpdateTaskRequest,
    context: SessionContext = Depends(get_current_session),
):
    try:
        return task_service.update_task_by_ref(
            task_ref, context.user_id, payload
        )
    except TaskRelationError as exc:
        raise task_relation_error(exc) from exc
    except TaskNotFoundError as exc:
        raise task_not_found() from exc


@router.patch("/{task_ref}/status", response_model=TaskResponse)
def update_task_status(
    task_ref: str,
    payload: UpdateTaskStatusRequest,
    context: SessionContext = Depends(get_current_session),
):
    try:
        return task_service.update_task_by_ref(
            task_ref,
            context.user_id,
            UpdateTaskRequest(status=payload.status),
        )
    except TaskNotFoundError as exc:
        raise task_not_found() from exc


@router.delete("/{task_ref}", status_code=204)
def delete_task(
    task_ref: str,
    context: SessionContext = Depends(get_current_session),
):
    try:
        task_service.delete_task_by_ref(task_ref, context.user_id)
    except TaskNotFoundError as exc:
        raise task_not_found() from exc
